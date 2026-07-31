import SwiftUI
import PhotosUI
import UIKit

// =====================================================================
// MARK: - UIImage segédek (átméretezés + tömörítés)
// =====================================================================

extension UIImage {
    /// Nyugtafotóhoz optimalizált tömörítés:
    /// max 1 200 px a hosszabb oldalon, majd JPEG minőség iterálva
    /// amíg a fájlméret ≤ 500 KB alá nem kerül (CloudKit-barát).
    func compressedForReceipt(maxDimension: CGFloat = 1200,
                              maxBytes: Int = 500_000) -> Data? {
        // 1. Átméretezés, ha szükséges
        let img = resized(maxDimension: maxDimension)
        // 2. JPEG tömörítés – minőséget csökkentjük, amíg belefér
        var quality: CGFloat = 0.80
        while quality >= 0.10 {
            if let data = img.jpegData(compressionQuality: quality),
               data.count <= maxBytes {
                return data
            }
            quality -= 0.10
        }
        return img.jpegData(compressionQuality: 0.10)
    }

    private func resized(maxDimension: CGFloat) -> UIImage {
        let maxDim = max(size.width, size.height)
        guard maxDim > maxDimension else { return self }
        let scale = maxDimension / maxDim
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: newSize).image { _ in
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

// =====================================================================
// MARK: - Kamera wrapper (UIImagePickerController → SwiftUI)
// =====================================================================

struct CameraPicker: UIViewControllerRepresentable {
    @Binding var imageData: Data?
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        // Csak kamera. Ha nincs (pl. Simulator), nem nyitjuk meg – a hívó oldal
        // a `CameraPicker.isCameraAvailable`-vel előzetesen ellenőrzi az elérhetőséget.
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            picker.sourceType = .camera
        }
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    /// Igaz, ha az eszközön elérhető a kamera (Simulatoron mindig false).
    static var isCameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    class Coordinator: NSObject,
                       UIImagePickerControllerDelegate,
                       UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.imageData = img.compressedForReceipt()
            }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// =====================================================================
// MARK: - Teljes képernyős nyugtanézet
// =====================================================================

struct ReceiptViewer: View {
    let data: Data
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    private var image: UIImage? { UIImage(data: data) }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            if let img = image {
                ScrollView([.horizontal, .vertical], showsIndicators: false) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .gesture(
                            MagnifyGesture()
                                .onChanged { v in
                                    scale = max(1, min(lastScale * v.magnification, 5))
                                }
                                .onEnded { _ in lastScale = scale }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.spring(response: 0.4)) {
                                scale = scale > 1 ? 1 : 2
                                lastScale = scale
                            }
                        }
                }
            } else {
                Image(systemName: "photo.badge.exclamationmark")
                    .font(.scaled(48)).foregroundStyle(.white.opacity(0.4))
            }

            // Bezárás
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.scaled(30))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .black.opacity(0.5))
            }
            .padding(18)

            // Megosztás
            if let img = image {
                VStack {
                    Spacer()
                    ShareLink(item: Image(uiImage: img), preview: SharePreview("receipt.title")) {
                        Label("receipt.share", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 20).padding(.vertical, 10)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .padding(.bottom, 32)
                }
            }
        }
        .statusBarHidden()
    }
}

// =====================================================================
// MARK: - Nyugtafotó szekció (beágyazható a FuelEntryForm-ba)
// =====================================================================

struct ReceiptPhotoSection: View {
    @Binding var imageData: Data?

    @State private var showSourceChoice = false
    @State private var showCamera = false
    @State private var showPhotoPicker = false
    @State private var showViewer = false
    @State private var selectedItem: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("receipt.title")
                .font(.caption).fontWeight(.medium)
                .foregroundStyle(Palette.sub).padding(.leading, 2)

            if let data = imageData, let img = UIImage(data: data) {
                // ── Thumbnail + kezelő gombok ─────────────────────────
                ZStack(alignment: .topTrailing) {
                    Button { showViewer = true } label: {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 160)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())

                    HStack(spacing: 8) {
                        // Csere
                        Button { showSourceChoice = true } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.scaled(13, .semibold))
                                .foregroundStyle(Palette.ink)
                                .frame(width: 30, height: 30)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .buttonStyle(PressableStyle())

                        // Törlés
                        Button { withAnimation { imageData = nil } } label: {
                            Image(systemName: "trash")
                                .font(.scaled(13, .semibold))
                                .foregroundStyle(Palette.danger)
                                .frame(width: 30, height: 30)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .buttonStyle(PressableStyle())
                    }
                    .padding(8)
                }

                Text("receipt.tap.hint")
                    .font(.caption2).foregroundStyle(Palette.sub)
                    .padding(.leading, 2)

            } else {
                // ── Hozzáadás gomb ────────────────────────────────────
                Button { showSourceChoice = true } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Palette.accentSoft).frame(width: 38, height: 38)
                            Image(systemName: "camera.viewfinder")
                                .font(.scaled(16, .semibold))
                                .foregroundStyle(Palette.accent)
                        }
                        Text("receipt.add")
                            .font(.subheadline).fontWeight(.medium).foregroundStyle(Palette.accent)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption).foregroundStyle(Palette.sub)
                    }
                    .padding(14)
                    .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressableStyle())
            }
        }
        // ── Forrásválasztó ───────────────────────────────────────────
        .confirmationDialog("receipt.source.title", isPresented: $showSourceChoice,
                            titleVisibility: .visible) {
            // Kamera opció csak akkor, ha az eszközön van (Simulatoron nincs)
            if CameraPicker.isCameraAvailable {
                Button("receipt.camera") { showCamera = true }
            }
            Button("receipt.library") { showPhotoPicker = true }
            Button("cancel", role: .cancel) {}
        }
        // ── Kamera ───────────────────────────────────────────────────
        .sheet(isPresented: $showCamera) {
            CameraPicker(imageData: $imageData)
                .ignoresSafeArea()
        }
        // ── Fotótár (iOS 17 – engedély nem szükséges) ────────────────
        .photosPicker(isPresented: $showPhotoPicker,
                      selection: $selectedItem,
                      matching: .images)
        .onChange(of: selectedItem) { _, newItem in
            Task {
                guard let item = newItem else { return }
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img  = UIImage(data: data) {
                    await MainActor.run {
                        imageData = img.compressedForReceipt()
                    }
                }
            }
        }
        // ── Teljes képernyős nézet ───────────────────────────────────
        .sheet(isPresented: $showViewer) {
            if let data = imageData { ReceiptViewer(data: data) }
        }
    }
}

// =====================================================================
// MARK: - Kis kamera-ikon (FuelRow jelölő)
// =====================================================================

struct ReceiptBadge: View {
    var body: some View {
        Image(systemName: "camera.fill")
            .font(.scaled(9, .bold))
            .foregroundStyle(Palette.accent)
            .padding(4)
            .background(Palette.accentSoft, in: Circle())
    }
}

struct AttachmentBadge: View {
    var body: some View {
        Image(systemName: "doc.fill")
            .font(.scaled(9, .bold))
            .foregroundStyle(Palette.accent)
            .padding(4)
            .background(Palette.accentSoft, in: Circle())
    }
}

// =====================================================================
// MARK: - Dokumentum-melléklet szekció (beágyazható a ServiceForm-ba)
// =====================================================================
// PDF, szöveges és általános dokumentum-fájlok bemásolása. A kiválasztott
// fájlt belolvassuk Data-ba (külső tárolás SwiftData-ban), és tároljuk a
// fájl nevét – a felhasználó látja és újra megnyithatja a Files-ban.

import UniformTypeIdentifiers

struct DocumentAttachmentSection: View {
    @Binding var data: Data?
    @Binding var name: String

    @State private var showImporter = false
    @State private var sharingURL: URL? = nil
    @State private var importError: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("attach.title")
                .font(.caption).fontWeight(.medium)
                .foregroundStyle(Palette.sub).padding(.leading, 2)

            if let d = data, !name.isEmpty {
                // ── Csatolmány előnézet + művelet ─────────────────────
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Palette.accentSoft).frame(width: 38, height: 38)
                        Image(systemName: iconName(for: name))
                            .font(.scaled(16, .semibold))
                            .foregroundStyle(Palette.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: name)
                            .font(.scaled(14, .semibold)).foregroundStyle(Palette.ink)
                            .lineLimit(1).truncationMode(.middle)
                        Text(verbatim: ByteCountFormatter.string(fromByteCount: Int64(d.count),
                                                                 countStyle: .file))
                            .font(.scaled(11)).foregroundStyle(Palette.sub)
                    }
                    Spacer(minLength: 0)
                    // Megosztás / előnézet
                    Button {
                        sharingURL = writeTempFile(data: d, name: name)
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.scaled(15, .semibold))
                            .foregroundStyle(Palette.accent)
                            .frame(width: 32, height: 32)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                    // Törlés
                    Button {
                        withAnimation { data = nil; name = "" }
                    } label: {
                        Image(systemName: "trash")
                            .font(.scaled(13, .semibold))
                            .foregroundStyle(Palette.danger)
                            .frame(width: 32, height: 32)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                }
                .padding(12)
                .background(Palette.paper,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                // ── Hozzáadás gomb ────────────────────────────────────
                Button { showImporter = true } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Palette.accentSoft).frame(width: 38, height: 38)
                            Image(systemName: "doc.badge.plus")
                                .font(.scaled(16, .semibold))
                                .foregroundStyle(Palette.accent)
                        }
                        Text("attach.add")
                            .font(.scaled(15, .medium))
                            .foregroundStyle(Palette.accent)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption).foregroundStyle(Palette.sub)
                    }
                    .padding(14)
                    .background(Palette.paper,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressableStyle())
            }

            if let err = importError {
                Text(verbatim: err)
                    .font(.scaled(11)).foregroundStyle(Palette.danger)
                    .padding(.leading, 2)
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.pdf, .plainText, .commaSeparatedText,
                                  .rtf, .spreadsheet, .image, .data],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
        .sheet(item: $sharingURL) { url in
            ShareSheet(items: [url])
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didStart = url.startAccessingSecurityScopedResource()
            defer { if didStart { url.stopAccessingSecurityScopedResource() } }
            do {
                let raw = try Data(contentsOf: url)
                // CloudKit-barát határ: 10 MB. Felette figyelmeztetünk.
                if raw.count > 10 * 1024 * 1024 {
                    importError = String(localized: "attach.error.large")
                    return
                }
                data = raw
                name = url.lastPathComponent
                importError = nil
            } catch {
                importError = error.localizedDescription
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }

    private func iconName(for filename: String) -> String {
        let lower = filename.lowercased()
        if lower.hasSuffix(".pdf") { return "doc.richtext.fill" }
        if lower.hasSuffix(".csv") || lower.hasSuffix(".xlsx") || lower.hasSuffix(".xls") {
            return "tablecells.fill"
        }
        if lower.hasSuffix(".txt") || lower.hasSuffix(".rtf") || lower.hasSuffix(".doc") || lower.hasSuffix(".docx") {
            return "doc.text.fill"
        }
        if lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".png") || lower.hasSuffix(".heic") {
            return "photo.fill"
        }
        return "doc.fill"
    }

    private func writeTempFile(data: Data, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

// `URL` mint sheet `item` – Identifiable wrapper az URL-hez.
extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

// UIActivityViewController wrapper a megosztáshoz.
private struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
