import Foundation
import JavaScriptCore

struct GameEngineError: Error, CustomStringConvertible {
    let description: String
}

/// The game's own script, with no web page. Use it from one place at a time.
final class GameEngine {
    static let width = 1920, height = 1080

    private final class Failure { var message: String? }
    private let context: JSContext
    private let failure = Failure()
    private var strings: [String] = [] // the script's list only ever grows, so each string crosses over once

    init(script: String) throws {
        guard let context = JSContext() else { throw GameEngineError(description: "JavaScriptCore did not start") }
        self.context = context
        context.exceptionHandler = { [failure] _, error in failure.message = error?.toString() ?? "unknown script error" }
        let measure: @convention(block) (String, String) -> Double = { CanvasPlayer.measure($0, font: $1) }
        context.setObject(measure, forKeyedSubscript: "nativeMeasure" as NSString)
        context.evaluateScript(script)
        try check()
        try call("tvLoad", [Self.width, Self.height])
    }

    func scene(_ campaign: String) throws { try call("tvScene", [campaign]) }

    func frame(ms: Double) throws -> RecordedFrame {
        let frame = try call("tvFrame", [ms])
        guard let count = frame.objectForKeyedSubscript("n").map({ Int($0.toInt32()) }), let buffer = frame.objectForKeyedSubscript("buf"), let list = frame.objectForKeyedSubscript("strings"),
              let global = context.jsGlobalContextRef else { throw GameEngineError(description: "tvFrame gave no frame") }
        let length = Int(list.objectForKeyedSubscript("length").toInt32())
        while strings.count < length { strings.append(list.atIndex(strings.count).toString()) }
        // The whole list in one copy: asking for the numbers one at a time would cost more than drawing them.
        var error: JSValueRef?
        guard let object = JSValueToObject(global, buffer.jsValueRef, &error), JSValueGetTypedArrayType(global, object, &error) == kJSTypedArrayTypeFloat64Array,
              count >= 0, count <= JSObjectGetTypedArrayLength(global, object, &error),
              let start = JSObjectGetTypedArrayBytesPtr(global, object, &error), error == nil else { throw GameEngineError(description: "tvFrame gave no numbers") }
        let numbers = UnsafeBufferPointer(start: start.assumingMemoryBound(to: Double.self), count: count)
        return RecordedFrame(commands: Array(numbers), strings: strings)
    }

    @discardableResult
    private func call(_ name: String, _ arguments: [Any]) throws -> JSValue {
        guard let function = context.objectForKeyedSubscript(name), !function.isUndefined else { throw GameEngineError(description: "the script has no \(name)") }
        let result = function.call(withArguments: arguments)
        try check()
        guard let result else { throw GameEngineError(description: "\(name) gave nothing back") }
        return result
    }

    private func check() throws {
        guard let message = failure.message else { return }
        failure.message = nil
        throw GameEngineError(description: message)
    }
}
