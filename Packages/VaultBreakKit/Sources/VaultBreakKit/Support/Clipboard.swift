import Foundation

#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

/// Abstraction over pasteboard write/clear for unit tests.
public protocol PasteboardProviding: AnyObject {
    func setString(_ value: String)
    func clearString()
    func currentString() -> String?
}

public final class SystemPasteboard: PasteboardProviding {
    public init() {}

    public func setString(_ value: String) {
        #if canImport(AppKit)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = value
        #endif
    }

    public func clearString() {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        #elseif canImport(UIKit)
        UIPasteboard.general.string = ""
        #endif
    }

    public func currentString() -> String? {
        #if canImport(AppKit)
        return NSPasteboard.general.string(forType: .string)
        #elseif canImport(UIKit)
        return UIPasteboard.general.string
        #else
        return nil
        #endif
    }
}

/// Schedules delayed work (e.g. clipboard clear). Injectable for tests.
public protocol ClipboardClearScheduling: AnyObject {
    func schedule(after delay: TimeInterval, block: @escaping () -> Void)
    func cancelScheduled()
}

public final class DispatchClipboardClearScheduler: ClipboardClearScheduling {
    private var pending: DispatchWorkItem?

    public init() {}

    public func schedule(after delay: TimeInterval, block: @escaping () -> Void) {
        cancelScheduled()
        let item = DispatchWorkItem(block: block)
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    public func cancelScheduled() {
        pending?.cancel()
        pending = nil
    }
}

/// Copies a string to the pasteboard and clears it after a delay. Reschedules on repeat copy.
public final class ClipboardClearService {
    let pasteboard: PasteboardProviding
    let scheduler: ClipboardClearScheduling
    let clearAfterSeconds: TimeInterval

    public init(
        pasteboard: PasteboardProviding = SystemPasteboard(),
        scheduler: ClipboardClearScheduling = DispatchClipboardClearScheduler(),
        clearAfterSeconds: TimeInterval = 30
    ) {
        self.pasteboard = pasteboard
        self.scheduler = scheduler
        self.clearAfterSeconds = clearAfterSeconds
    }

    public func copyWithTimedClear(_ value: String) {
        pasteboard.setString(value)
        scheduler.schedule(after: clearAfterSeconds) { [weak self] in
            self?.pasteboard.clearString()
        }
    }

    public func cancelPendingClear() {
        scheduler.cancelScheduled()
    }
}
