import Foundation
import VoxCore

/// The sounds of the instruments. They are read once, when the first instrument plays, and take about 65 MB.
enum SoundBank {
    static let font: SoundFont? = Bundle.main.url(forResource: "GeneralUser-GS", withExtension: "sf2").flatMap { try? SoundFont(url: $0) }
}
