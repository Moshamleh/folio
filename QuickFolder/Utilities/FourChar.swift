import Foundation
import Carbon

extension String {
    var fourCharCodeValue: OSType {
        var result: UInt32 = 0
        for scalar in unicodeScalars {
            result = (result << 8) + scalar.value
        }
        return OSType(result)
    }
}