import Foundation

/// Finds private macOS functions at run time, so one that Apple removes turns off a single feature
/// instead of stopping macMender from launching.
enum PrivateSymbol {
    static func resolve<T>(_ names: String..., framework: String, as type: T.Type) -> T? {
        resolve(names, framework: framework, as: type)
    }

    static func resolve<T>(_ names: [String], framework: String, as type: T.Type) -> T? {
        _ = load(framework)
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        for name in names {
            if let pointer = dlsym(defaultHandle, name) { return unsafeBitCast(pointer, to: type) }
        }
        return nil
    }

    @discardableResult
    static func load(_ framework: String) -> Bool {
        dlopen("/System/Library/PrivateFrameworks/\(framework).framework/\(framework)", RTLD_LAZY) != nil
    }
}
