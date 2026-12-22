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
                    SuccessView(bytes: freed) { dismiss() }
                } else if lib.binItems.isEmpty {
                    ContentUnavailableView("Corbeille vide", systemImage: "trash", description: Text("Swipe à gauche pour ajouter des photos ici. Rien n'est supprimé avant que tu confirmes."))
                } else {
                    grid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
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
                    BigSize(bytes: lib.binBytes, size: 128).padding(.horizontal, 16)
                    SafetyNet(items: items) { lib.decide($0, nil) }.padding(.horizontal, 16).padding(.top, 8)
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
                                        .foregroundStyle(.white).padding(6).background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                                    }
                                    .overlay(alignment: .topTrailing) { GreaseMark(kind: .cross, width: 4).frame(width: 22, height: 22).padding(8) }
                                    .accessibilityElement()
                                    .accessibilityLabel("\(it.isVideo ? "Vidéo" : "Photo") du \(Fmt.date(it.date)), \(Fmt.size(it.size))")
                                    .accessibilityHint("Restaurer")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Color.clear.frame(height: 120)
                }
            }
            BottomAction(title: "Supprimer \(Fmt.items(items.count))",
                         subtitle: "iOS te demandera de confirmer. Récupérable 30 jours dans « Supprimés récemment ».",
                         busy: deleting, disabled: false) {
                Task {
                    deleting = true
                    let r = await lib.emptyBin()
                    deleting = false
                    if r.ok { UINotificationFeedbackGenerator().notificationOccurred(.success); withAnimation(.spring) { freed = r.bytes } }
                }
            }
        }
    }
}
