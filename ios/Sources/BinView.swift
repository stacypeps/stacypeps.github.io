import SwiftUI
import Photos

struct BinView: View {
    @Environment(Library.self) private var lib
    @Environment(\.dismiss) private var dismiss
    @State private var deleting = false
    @State private var freed: Int64?
    @State private var confirmRestore = false
    /// Ce qui sera libéré sur l'iPhone, quand une partie n'est que sur iCloud
    @State private var phone: Int64?

    var body: some View {
        NavigationStack {
            Group {
                if let freed {
                    SuccessView(bytes: freed, phone: phone) { dismiss() }
                } else if lib.binItems.isEmpty {
                    TriEmpty(title: "Corbeille vide", text: "Swipe à gauche pour ajouter des photos ici. Rien n'est supprimé avant que tu confirmes.")
                } else {
                    grid
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(TableBackground())
            .navigationTitle("Corbeille")
            .task(id: lib.binCount) {
                guard freed == nil, !deleting else { return }
                let p = await Place.onPhone(lib.binItems)
                if !Task.isCancelled { phone = p }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                TriClose { dismiss() }
                if !lib.binItems.isEmpty && freed == nil {
                    TriBarText(title: "Tout restaurer") { confirmRestore = true }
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
                    BigSize(bytes: lib.binBytes, size: 128).padding(.horizontal, TriTheme.margin)
                    if let phone {
                        Text("Sur cet iPhone, environ \(Fmt.size(phone)). Le reste n'est que sur iCloud : c'est là que la place se libère.")
                            .font(.subheadline).foregroundStyle(.triText2).fixedSize(horizontal: false, vertical: true).padding(.horizontal, TriTheme.margin)
                    }
                    SafetyNet(items: items) { lib.decide($0, nil) }.padding(.horizontal, TriTheme.margin).padding(.top, 8)
                    Text("Touche une photo pour la restaurer.").font(.footnote).foregroundStyle(.triText2).padding(.horizontal, TriTheme.margin).padding(.top, 8)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3) {
                        ForEach(items) { it in
                            Button {
                                withAnimation(.snappy) { lib.decide(it, nil) }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } label: {
                                Color.clear.aspectRatio(1, contentMode: .fit)
                                    .overlay(AssetImage(asset: it.asset, target: CGSize(width: 130, height: 130)))
                                    .clipped().contentShape(Rectangle())   // une image large ne prend pas les touches de sa voisine
                                    .overlay(alignment: .bottomLeading) {
                                        EdgePrint(it.isVideo ? "\(Fmt.size(it.size)) · \(Fmt.duration(it.duration))" : Fmt.size(it.size)).padding(4)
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
