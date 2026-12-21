import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class HeroImageStore {
    private(set) var images: [Int: UIImage] = [:]

    @ObservationIgnored private let directory: URL

    init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directory = base
                .appendingPathComponent("MIUICalendar", isDirectory: true)
                .appendingPathComponent("heroes", isDirectory: true)
        }
        loadAll()
    }

    func image(for date: Date) -> UIImage? {
        images[CalendarMath.dayKey(date)]
    }

    func save(_ image: UIImage, for date: Date) {
        let key = CalendarMath.dayKey(date)
        let normalized = normalize(image)
        images[key] = normalized
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let data = normalized.jpegData(compressionQuality: 0.9) {
            try? data.write(to: fileURL(for: key), options: .atomic)
        }
    }

    func remove(for date: Date) {
        let key = CalendarMath.dayKey(date)
        images[key] = nil
        try? FileManager.default.removeItem(at: fileURL(for: key))
    }

    private func loadAll() {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ) else { return }

        for file in files where file.pathExtension.lowercased() == "jpg" {
            guard let key = Int(file.deletingPathExtension().lastPathComponent),
                  let image = UIImage(contentsOfFile: file.path) else { continue }
            images[key] = image
        }
    }

    private func fileURL(for key: Int) -> URL {
        directory.appendingPathComponent("\(key).jpg")
    }

    private func normalize(_ image: UIImage) -> UIImage {
        let maxSide: CGFloat = 1_600
        let side = max(image.size.width, image.size.height)
        guard side > maxSide else { return image }
        let scale = maxSide / side
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
