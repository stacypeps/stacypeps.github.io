import SwiftUI
import Photos

struct BinView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var deleting = false
    @State private var freed: Int64?
    @State private var confirmRestore = false

    var body: some View {
        NavigationStack {
            Group {
                if let freed {
                    VStack(spacing: 16) {
                        Text("🎉").font(.system(size: 70))
                        Text(Fmt.size(freed)).font(.system(size: 48, weight: .heavy, design: .rounded)).foregroundStyle(.triAccent)
                        Text("supprimés de ta galerie. Ils restent 30 jours dans Photos › Supprimés récemment : vide cet album pour récupérer la place tout de suite.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 30)
                        Button("Terminé") { dismiss() }.buttonStyle(.borderedProminent).controlSize(.large)
                    }
                } else if lib.binItems.isEmpty {
                    ContentUnavailableView("Corbeille vide", systemImage: "trash", description: Text("Swipe à gauche pour ajouter des photos ici. Rien n'est supprimé avant que tu confirmes."))
                } else {
                    grid
                }
            }
            .navigationTitle("Corbeille")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Fermer") { dismiss() } }
                if !lib.binItems.isEmpty && freed == nil {
                    ToolbarItem(placement: .topBarTrailing) { Button("Tout restaurer") { confirmRestore = true } }
                }
            }
            .confirmationDialog("Tout restaurer ?", isPresented: $confirmRestore, titleVisibility: .visible) {
                Button("Tout restaurer") { lib.restoreAll() }
            } message: { Text("Les éléments redeviendront « à trier ».") }
        }
    }

    private var grid: some View {
        let items = lib.binItems
        return ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Touche une photo pour la restaurer.").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.top, 8)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
                        ForEach(items) { it in
                            Button {
                                withAnimation(.snappy) { lib.decide(it, nil) }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                Color.clear.aspectRatio(1, contentMode: .fit)
                                    .overlay(AssetImage(asset: it.asset, target: CGSize(width: 130, height: 130)))
                                    .clipped()
                                    .overlay(alignment: .bottomLeading) {
                                        HStack {
                                            Text(Fmt.size(it.size)).font(.caption2.bold())
                                            Spacer()
                                            if it.isVideo { Text(Fmt.duration(it.duration)).font(.caption2) }
                                        }
                                        .padding(6).background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                                    }
                                    .overlay(alignment: .topTrailing) {
                                        Image(systemName: "arrow.uturn.backward.circle.fill").font(.title3).symbolRenderingMode(.palette).foregroundStyle(.white, .black.opacity(0.5)).padding(5)
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Color.clear.frame(height: 120)
                }
            }
            VStack(spacing: 8) {
                Button {
                    Task {
                        deleting = true
                        let r = await lib.emptyBin()
                        deleting = false
                        if r.ok { UINotificationFeedbackGenerator().notificationOccurred(.success); withAnimation(.spring) { freed = r.bytes } }
                    }
                } label: {
                    HStack(spacing: 10) {
                        if deleting { ProgressView().tint(.white) } else { Image(systemName: "trash.fill") }
                        Text("Supprimer \(Fmt.count(items.count)) éléments · \(Fmt.size(lib.binBytes))").font(.headline)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                    .background(.red, in: RoundedRectangle(cornerRadius: 18)).foregroundStyle(.white)
                }
                .disabled(deleting)
                Text("iOS te demandera de confirmer. Ils resteront 30 jours dans « Supprimés récemment ».")
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.ultraThinMaterial)
        }
    }
}
