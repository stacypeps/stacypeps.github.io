import SwiftUI
import Photos

// MARK: - Premier lancement

struct OnboardingView: View {
    @Environment(Library.self) private var lib
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 20)
            TriLogo().frame(width: 76, height: 76)
                .scaleEffect(appear || reduceMotion ? 1 : 0.85).opacity(appear ? 1 : 0)
            Text("Fais de la place.\nGarde l'essentiel.")
                .font(.system(size: 34, weight: .bold)).padding(.top, 26)
            Text("Tri analyse ta photothèque directement sur ton iPhone et te montre ce qui prend de la place. C'est toujours toi qui décides.")
                .font(.body).foregroundStyle(.triText2).padding(.top, 12)
            VStack(alignment: .leading, spacing: 20) {
                Benefit(symbol: "scalemass", title: "Repère les gros fichiers", text: "Vidéos lourdes, enregistrements d'écran, vieilles captures.")
                Benefit(symbol: "doc.on.doc", title: "Retrouve les doublons", text: "Les copies exactes sont vérifiées fichier par fichier.")
                Benefit(symbol: "hand.raised", title: "Rien sans ton accord", text: "Tu vérifies tout, et iOS te redemande avant chaque suppression.")
            }
            .padding(.top, 34)
            Spacer(minLength: 20)
            VStack(spacing: 12) {
                TriPrimaryButton(title: "Analyser ma photothèque") { Task { await lib.requestAccess() } }
                Text("iOS va te demander l'accès à tes photos. Choisis « Autoriser l'accès complet » pour que Tri voie toute la photothèque. L'analyse se fait uniquement sur l'iPhone : aucune photo n'est envoyée.")
                    .font(.footnote).foregroundStyle(.triText2).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 12)
        .background(TriTheme.background.ignoresSafeArea())
        .onAppear { withAnimation(.spring(duration: 0.7)) { appear = true } }
    }
}

struct Benefit: View {
    let symbol: String; let title: String; let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(.triAccent)
                .frame(width: 40, height: 40).background(.triSurface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.triText2)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct TriLogo: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.triSurface2)
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(TriTheme.text2.opacity(0.35))
                .frame(width: 28, height: 36).rotationEffect(.degrees(-12)).offset(x: -9)
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.triAccent)
                .frame(width: 28, height: 36).rotationEffect(.degrees(8)).offset(x: 8)
                .overlay(Image(systemName: "checkmark").font(.system(size: 15, weight: .black)).foregroundStyle(.black).rotationEffect(.degrees(8)).offset(x: 8))
        }
        .accessibilityHidden(true)
    }
}

struct DeniedView: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.badge.exclamationmark").font(.system(size: 56)).foregroundStyle(.triText2)
            Text("Tri n'a pas accès à tes photos").font(.title2.bold()).multilineTextAlignment(.center)
            Text("Pour trouver ce qui prend de la place, Tri doit pouvoir lire ta photothèque. Tu peux l'autoriser dans Réglages › Tri › Photos.")
                .foregroundStyle(.triText2).multilineTextAlignment(.center)
            TriPrimaryButton(title: "Ouvrir les Réglages") {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TriTheme.background.ignoresSafeArea())
    }
}

// MARK: - Accueil

struct MainView: View {
    @Environment(Library.self) private var lib
    @State private var session: Category?
    @State private var showBin = false
    @State private var showExpress = false
    @State private var showCompress = false
    @State private var showSettings = false
    @State private var compare: Category?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if lib.scanning && lib.items.isEmpty {
                        ScanningCard(progress: lib.scanProgress)
                    } else {
                        StorageSummary()
                        PotentialCard(express: { showExpress = true }, swipe: { session = .heaviest })
                        if lib.status == .limited { LimitedBanner() }
                        ForEach(CategorySection.allCases, id: \.self) { section in
                            let cats = section.categories.filter { lib.stats(for: $0).count > 0 }
                            if !cats.isEmpty {
                                TriSectionHeader(title: section.title)
                                VStack(spacing: 0) {
                                    ForEach(Array(cats.enumerated()), id: \.element) { i, c in
                                        OpportunityRow(category: c) { open(c) }
                                        if i < cats.count - 1 { Divider().overlay(TriTheme.separator).padding(.leading, 76) }
                                    }
                                }
                                .background(RoundedRectangle(cornerRadius: TriTheme.radiusL, style: .continuous).fill(.triSurface))
                            }
                        }
                        if !lib.history.isEmpty { HistoryCard() }
                    }
                }
                .padding(.horizontal, TriTheme.margin).padding(.bottom, 30)
            }
            .background(TriTheme.background.ignoresSafeArea())
            .navigationTitle("Ta photothèque")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showBin = true } label: {
                        Image(systemName: "trash")
                            .overlay(alignment: .topTrailing) {
                                if lib.binCount > 0 {
                                    Text("\(min(lib.binCount, 999))").font(.system(size: 10, weight: .bold)).padding(.horizontal, 4).padding(.vertical, 1)
                                        .background(.triDanger, in: Capsule()).foregroundStyle(.white).offset(x: 10, y: -8)
                                }
                            }
                    }
                    .accessibilityLabel(lib.binCount > 0 ? "Corbeille de Tri, \(lib.binCount) éléments" : "Corbeille de Tri, vide")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Réglages")
                }
            }
            .refreshable { await lib.scan() }
        }
        .fullScreenCover(item: $session) { c in SwipeSession(category: c) }
        .fullScreenCover(isPresented: $showExpress) { ExpressView() }
        .fullScreenCover(item: $compare) { c in CompareView(category: c) }
        .fullScreenCover(isPresented: $showCompress) { CompressAllView() }
        .sheet(isPresented: $showBin) { BinView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .task(id: lib.items.count) {
            // Captures automatiques pour la compilation dans le cloud
            guard !lib.items.isEmpty, let s = ProcessInfo.processInfo.environment["TRI_SCREEN"] else { return }
            try? await Task.sleep(for: .seconds(2))
            switch s {
            case "express": showExpress = true
            case "swipe": session = .heaviest
            case "compress": session = .videos
            case "bin": showBin = true
            case "compressall": showCompress = true
            case "settings": showSettings = true
            case "compare": compare = lib.compareGroups(for: .bursts).isEmpty ? .similar : .bursts
            default: break
            }
        }
    }

    private func open(_ c: Category) {
        if c == .videos, !lib.compressible.isEmpty { showCompress = true }
        else if (c == .similar || c == .bursts), !lib.compareGroups(for: c).isEmpty { compare = c }
        else { session = c }
    }
}

struct ScanningCard: View {
    let progress: Double
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Analyse de ta photothèque…").font(.headline)
            ProgressView(value: progress).tint(.triAccent)
            Text("Tri mesure chaque photo et vidéo, sur l'iPhone. La première fois, ça peut prendre une minute ; ensuite c'est instantané.")
                .font(.subheadline).foregroundStyle(.triText2)
        }
        .triCard()
        .padding(.top, 30)
    }
}

// MARK: Synthèse

struct StorageSummary: View {
    @Environment(Library.self) private var lib
    var body: some View {
        var pb: Int64 = 0, vb: Int64 = 0, pc = 0, vc = 0
        for it in lib.items { if it.isVideo { vb += it.size; vc += 1 } else { pb += it.size; pc += 1 } }
        let total = max(pb + vb, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Taille de tes photos et vidéos").font(.subheadline).foregroundStyle(.triText2)
            Text(Fmt.size(pb + vb)).font(.system(size: 42, weight: .bold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText())
            GeometryReader { g in
                HStack(spacing: 3) {
                    Capsule().fill(.triMint).frame(width: max(6, (g.size.width - 3) * CGFloat(Double(pb) / Double(total))))
                    Capsule().fill(.triInfo)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
            HStack(spacing: 18) {
                Legend(color: TriTheme.mint, text: "\(Fmt.count(pc)) photos · \(Fmt.size(pb))")
                Legend(color: TriTheme.info, text: "\(Fmt.count(vc)) vidéos · \(Fmt.size(vb))")
            }
            if let p = lib.analysisProgress {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Recherche des photos similaires et floues… \(Int(p * 100)) %").font(.footnote).foregroundStyle(.triText2)
                }
                .padding(.top, 2)
            } else if lib.hashing {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Vérification des doublons…").font(.footnote).foregroundStyle(.triText2)
                }
            }
        }
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
    }
}

struct Legend: View {
    let color: Color; let text: String
    var body: some View {
        HStack(spacing: 6) { Circle().fill(color).frame(width: 8, height: 8); Text(text).font(.caption).foregroundStyle(.triText2) }
    }
}

struct PotentialCard: View {
    @Environment(Library.self) private var lib
    let express: () -> Void
    let swipe: () -> Void
    var body: some View {
        let potential = potentialBytes
        let safe = lib.expressDefaultBytes
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Potentiel de nettoyage").font(.subheadline).foregroundStyle(.triText2)
                Text(potential > 0 ? "jusqu'à ≈ \(Fmt.size(potential))" : "Rien de lourd à signaler")
                    .font(.title.bold()).foregroundStyle(potential > 0 ? Color.triAccent : TriTheme.text)
                    .contentTransition(.numericText())
                Text(potential > 0 ? "Estimation : doublons, rafales, captures, photos à vérifier et vidéos à compresser. Rien n'est supprimé sans toi." : "Tu peux quand même trier tes plus gros fichiers.")
                    .font(.footnote).foregroundStyle(.triText2)
            }
            if potential > 0 {
                TriPrimaryButton(title: "Examiner le nettoyage", symbol: "sparkles", action: express)
                    .accessibilityHint(safe > 0 ? "Les doublons vérifiés sont présélectionnés, tu vérifies avant de supprimer" : "")
            }
            TriSecondaryButton(title: "Trier en swipant", symbol: "hand.draw", action: swipe)
        }
        .triCard()
    }
    private var potentialBytes: Int64 {
        let ids = lib.duplicateExtras.union(lib.burstExtras).union(lib.similarExtras).union(lib.blurry)
        var total: Int64 = 0
        for it in lib.items where lib.decisions[it.id] == nil && !it.isProtected {
            if ids.contains(it.id) || it.isScreenshot || it.isScreenRecording { total += it.size }
            else if Compressor.worthIt(it) { total += it.size - Compressor.estimate(it) }
        }
        return total
    }
}

struct OpportunityRow: View {
    @Environment(Library.self) private var lib
    let category: Category
    let action: () -> Void
    var body: some View {
        let s = lib.stats(for: category)
        let pending = category.needsAnalysis && lib.analysisProgress != nil
        Button(action: action) {
            HStack(spacing: 14) {
                Mosaic(items: lib.sample(for: category), symbol: category.symbol, tint: category.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(category.title).font(.headline).foregroundStyle(TriTheme.text)
                    Text(subtitle(s.count)).font(.footnote).foregroundStyle(.triText2).lineLimit(2)
                }
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(Fmt.size(s.bytes)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(TriTheme.text)
                    if pending { ProgressView().controlSize(.mini) }
                    else { Text(Fmt.count(s.count)).font(.caption).foregroundStyle(.triText2) }
                }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(category.title), \(s.count) éléments, \(Fmt.size(s.bytes))")
        .accessibilityHint(category.subtitle)
    }
    private func subtitle(_ n: Int) -> String {
        if category == .videos {
            let gain = lib.compressible.reduce(Int64(0)) { $0 + $1.size - Compressor.estimate($1) }
            if gain > 0 { return "Compresser peut faire gagner ≈ \(Fmt.size(gain))" }
        }
        return category.subtitle
    }
}

struct Mosaic: View {
    let items: [MediaItem]
    let symbol: String
    let tint: Color
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let first = items.first {
                AssetImage(asset: first.asset, target: CGSize(width: 64, height: 64))
                    .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.triSurface2).frame(width: 48, height: 48)
            }
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(tint, in: Circle())
                .overlay(Circle().strokeBorder(TriTheme.surface, lineWidth: 2))
                .offset(x: 5, y: 5)
        }
        .frame(width: 54, height: 54, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

struct LimitedBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 6) {
                Text("Accès limité").font(.subheadline.bold())
                Text("Tri ne voit que les photos que tu as choisies : les chiffres ne concernent pas toute ta photothèque.").font(.footnote).foregroundStyle(.triText2)
                Button("Autoriser toutes les photos") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.font(.footnote.bold())
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(.yellow.opacity(0.08), in: RoundedRectangle(cornerRadius: TriTheme.radiusS, style: .continuous))
    }
}

struct HistoryCard: View {
    @Environment(Library.self) private var lib
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TriSectionHeader(title: "Activité")
            VStack(spacing: 10) {
                HStack {
                    Text("Supprimé avec Tri").foregroundStyle(.triText2)
                    Spacer()
                    Text(Fmt.size(lib.freedTotal)).font(.headline).monospacedDigit()
                }
                ForEach(lib.history.prefix(5)) { h in
                    HStack {
                        Text(Fmt.date(h.date)).font(.footnote)
                        Spacer()
                        Text("\(Fmt.count(h.count)) éléments · \(Fmt.size(h.bytes))").font(.footnote).foregroundStyle(.triText2)
                    }
                }
                Text("Ces éléments sont passés par « Supprimés récemment » de Photos.").font(.caption).foregroundStyle(.triText2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .triCard()
        }
    }
}

// MARK: - Réglages

struct SettingsView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    var body: some View {
        NavigationStack {
            List {
                Section("Accès aux photos") {
                    HStack {
                        Text("État")
                        Spacer()
                        Text(lib.status == .authorized ? "Accès complet" : lib.status == .limited ? "Accès limité" : "Refusé").foregroundStyle(.triText2)
                    }
                    Button("Modifier dans Réglages") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                }
                Section("Analyse") {
                    Button("Relancer l'analyse") { Task { await lib.scan() }; dismiss() }
                    Button("Effacer mes décisions de tri", role: .destructive) { confirmReset = true }
                }
                Section("Confidentialité") {
                    Text("Tout se passe sur ton iPhone : les photos ne sont jamais envoyées. Tri garde seulement de petits fichiers (tailles, résultats d'analyse, tes décisions) dans son propre espace.")
                        .font(.footnote).foregroundStyle(.triText2)
                }
                Section("Bon à savoir") {
                    Text("Les favoris ⭐ ne sont jamais proposés. Swiper à gauche met dans la corbeille de Tri : rien n'est supprimé avant ta confirmation dans iOS. Les éléments supprimés restent 30 jours dans Photos › Supprimés récemment.")
                        .font(.footnote).foregroundStyle(.triText2)
                }
                Section {
                    HStack { Text("Version"); Spacer(); Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—").foregroundStyle(.triText2) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(TriTheme.background)
            .navigationTitle("Réglages").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("OK") { dismiss() } } }
            .confirmationDialog("Effacer toutes tes décisions ?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Effacer", role: .destructive) { lib.resetDecisions() }
            } message: { Text("Aucune photo n'est supprimée : elles redeviennent simplement « à trier ».") }
        }
    }
}
