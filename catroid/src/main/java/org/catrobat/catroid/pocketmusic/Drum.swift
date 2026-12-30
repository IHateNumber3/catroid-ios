import Foundation

/// General MIDI percussion note numbers used by Catroid's drum brick.
public enum Drum: Int, CaseIterable {
    case acousticBassDrum = 35
    case bassDrum = 36
    case sideStick = 37
    case snare = 38
    case handClap = 39
    case electricSnare = 40
    case lowFloorTom = 41
    case closedHiHat = 42
    case highFloorTom = 43
    case pedalHiHat = 44
    case lowTom = 45
    case openHiHat = 46
    case lowMidTom = 47
    case highMidTom = 48
    case crashCymbal = 49
    case highTom = 50
    case rideCymbal = 51
    case chineseCymbal = 52
    case rideBell = 53
    case tambourine = 54
    case splashCymbal = 55
    case cowbell = 56
    case crashCymbal2 = 57
    case vibraslap = 58
    case rideCymbal2 = 59
    case highBongo = 60
    case lowBongo = 61
    case muteHighConga = 62
    case openHighConga = 63
    case lowConga = 64
    case highTimbale = 65
    case lowTimbale = 66
    case highAgogo = 67
    case lowAgogo = 68
    case cabasa = 69
    case maracas = 70
    case shortWhistle = 71
    case longWhistle = 72
    case shortGuiro = 73
    case longGuiro = 74
    case claves = 75
    case highWoodBlock = 76
    case lowWoodBlock = 77
    case muteCuica = 78
    case openCuica = 79
    case muteTriangle = 80
    case openTriangle = 81

    public var midiNote: Int { rawValue }

    public static func getDrumFromProgram(_ program: Int) -> Drum {
        return Drum(rawValue: program) ?? .acousticBassDrum
    }
}

/// Value wrapper matching the Android PickableDrum spinner model.
public struct PickableDrum {
    public let value: Int
    public init(_ value: Int) { self.value = value }
}
