import Foundation

@main
struct TestMain {
    static func main() {
        var code: Int32 = 0
        if runColorSelfTest() != 0 { code = 1 }
        if runConfigSelfTest() != 0 { code = 1 }
        if runUISelfTest() != 0 { code = 1 }
        if runUpdateSelfTest() != 0 { code = 1 }
        exit(code)
    }
}
