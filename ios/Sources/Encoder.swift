import AVFoundation
import VideoToolbox

// MARK: - Encodeur vidéo
// Les préréglages d'Apple choisissent eux-mêmes le poids (28 Mbit/s mesurés là où on en annonçait 11).
// Ici le débit est fixé d'avance : le gain annoncé est le gain obtenu.

enum Encoder {
    struct Plan { let width: Int; let height: Int; let bitrate: Int }

    /// `nil` si la vidéo demande un traitement spécial (ralenti monté, vidéo spatiale) : on passe alors par Apple.
    static func encode(_ asset: AVAsset, plan: (CGSize) -> Plan, range: CMTimeRange?, canceller: CompressCanceller?,
                       progress: @escaping @MainActor (Double) -> Void) async throws -> URL? {
        guard asset is AVURLAsset, let track = try await asset.loadTracks(withMediaType: .video).first,
              try await asset.loadTracks(withMediaCharacteristic: .containsStereoMultiviewVideo).isEmpty else { return nil }
        let (natural, transform, fps, formats) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate, .formatDescriptions)
        let whole = try await asset.load(.duration), hdr = try await !asset.loadTracks(withMediaCharacteristic: .containsHDRVideo).isEmpty
        let size = plan(CGSize(width: abs(natural.width), height: abs(natural.height)))

        let reader = try AVAssetReader(asset: asset)
        if let range { reader.timeRange = range }
        let pixels = hdr ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        // L'image est réduite dès la lecture : jusqu'à 1,5 fois plus rapide, même résultat
        let picture = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: pixels, kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height
        ])
        picture.alwaysCopiesSampleData = false
        guard reader.canAdd(picture) else { return nil }
        reader.add(picture)

        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mov")
        let writer = try AVAssetWriter(outputURL: out, fileType: .mov)
        writer.metadata = try await asset.load(.metadata)
        var settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.hevc, AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: size.bitrate,
                AVVideoExpectedSourceFrameRateKey: max(1, Int(fps.rounded())),
                AVVideoProfileLevelKey: (hdr ? kVTProfileLevel_HEVC_Main10_AutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel) as String
            ] as [String: Any]
        ]
        if let c = colors(formats.first) { settings[AVVideoColorPropertiesKey] = c }
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else { return nil }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.transform = transform; input.expectsMediaDataInRealTime = false
        guard writer.canAdd(input) else { return nil }
        writer.add(input)
        var lanes = [Lane(output: picture, input: input)]

        // Le son est recopié tel quel
        for t in try await asset.loadTracks(withMediaType: .audio) {
            let o = AVAssetReaderTrackOutput(track: t, outputSettings: nil)
            let i = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: try await t.load(.formatDescriptions).first)
            i.expectsMediaDataInRealTime = false
            i.marksOutputTrackAsEnabled = try await t.load(.isEnabled)
            guard reader.canAdd(o), writer.canAdd(i) else { return nil }
            reader.add(o); writer.add(i); lanes.append(Lane(output: o, input: i))
        }

        let start = range?.start ?? .zero, length = max(0.01, (range?.duration ?? whole).seconds)
        guard reader.startReading(), writer.startWriting() else { throw reader.error ?? writer.error ?? CompressError.export("démarrage impossible") }
        writer.startSession(atSourceTime: start)
        for (n, l) in lanes.enumerated() { l.run(on: DispatchQueue(label: "tri.encode.\(n)", qos: .userInitiated)) }

        // On surveille au lieu d'attendre : si iOS coupe l'encodeur, il ne rappelle jamais
        var last = -1.0, moved = Date()
        while !lanes.allSatisfy(\.finished) {
            if canceller?.cancelled == true || writer.status == .failed || reader.status == .failed { break }
            let now = max(0, lanes[0].time - start.seconds)
            if now != last { last = now; moved = Date() } else if Date().timeIntervalSince(moved) > 20 { break }
            await progress(min(0.99, now / length))
            try? await Task.sleep(for: .milliseconds(100))
        }
        let complete = lanes.allSatisfy(\.finished) && reader.status == .completed && writer.status == .writing
        guard complete, canceller?.cancelled != true else {
            for l in lanes { l.stop() }
            // L'encodeur finit parfois l'image en cours : le ménage se fait derrière, « Annuler » répond tout de suite
            let r = reader, w = writer
            nonisolated(unsafe) let work = { r.cancelReading(); w.cancelWriting(); try? FileManager.default.removeItem(at: out) }
            DispatchQueue.global(qos: .utility).async { work() }
            if canceller?.cancelled == true { throw CompressError.cancelled }
            throw reader.error ?? writer.error ?? CompressError.interrupted
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: out)
            throw writer.error ?? CompressError.interrupted
        }
        return out
    }

    /// Couleurs de l'original, si ce sont des valeurs que l'encodeur connaît
    private static func colors(_ f: CMFormatDescription?) -> [String: String]? {
        guard let f, let e = CMFormatDescriptionGetExtensions(f) as? [CFString: Any],
              let p = e[kCMFormatDescriptionExtension_ColorPrimaries] as? String,
              let t = e[kCMFormatDescriptionExtension_TransferFunction] as? String,
              let m = e[kCMFormatDescriptionExtension_YCbCrMatrix] as? String,
              [AVVideoColorPrimaries_ITU_R_709_2, AVVideoColorPrimaries_P3_D65, AVVideoColorPrimaries_ITU_R_2020].contains(p),
              [AVVideoTransferFunction_ITU_R_709_2, AVVideoTransferFunction_ITU_R_2100_HLG, AVVideoTransferFunction_SMPTE_ST_2084_PQ].contains(t),
              [AVVideoYCbCrMatrix_ITU_R_709_2, AVVideoYCbCrMatrix_ITU_R_601_4, AVVideoYCbCrMatrix_ITU_R_2020].contains(m) else { return nil }
        return [AVVideoColorPrimariesKey: p, AVVideoTransferFunctionKey: t, AVVideoYCbCrMatrixKey: m]
    }

    /// Une piste, lue et réécrite sur sa propre file
    private final class Lane: @unchecked Sendable {
        let output: AVAssetReaderTrackOutput, input: AVAssetWriterInput
        private let lock = NSLock()
        private var _finished = false, _stopped = false, _time = 0.0
        init(output: AVAssetReaderTrackOutput, input: AVAssetWriterInput) { self.output = output; self.input = input }
        var finished: Bool { lock.withLock { _finished } }
        var time: Double { lock.withLock { _time } }
        func stop() { lock.withLock { _stopped = true } }

        func run(on queue: DispatchQueue) {
            input.requestMediaDataWhenReady(on: queue) { [self] in
                while input.isReadyForMoreMediaData {
                    if lock.withLock({ _finished || _stopped }) { return }
                    guard let b = output.copyNextSampleBuffer(), input.append(b) else {
                        input.markAsFinished()
                        lock.withLock { _finished = true }
                        return
                    }
                    let t = CMSampleBufferGetPresentationTimeStamp(b).seconds
                    if t.isFinite { lock.withLock { _time = max(_time, t) } }
                }
            }
        }
    }
}
