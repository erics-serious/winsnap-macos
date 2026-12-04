import ApplicationServices
import Foundation

/// Typed accessors over the C Accessibility API.
///
/// The raw API returns untyped `CFTypeRef`s and error codes; these helpers turn
/// them into Swift optionals so callers can simply write
/// `element.stringValue(kAXTitleAttribute)`.
///
/// Every getter checks the Core Foundation type ID before casting, because a
/// cast to a CF type (`as? AXValue`) always "succeeds" in Swift even when the
/// object is of another type.
extension AXUIElement {

    /// Raw attribute value, or `nil` if the attribute is missing / the app does not answer.
    func rawValue(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(self, attribute as CFString, &value)
        return error == .success ? value : nil
    }

    func stringValue(_ attribute: String) -> String? {
        rawValue(attribute) as? String
    }

    func boolValue(_ attribute: String) -> Bool? {
        (rawValue(attribute) as? NSNumber)?.boolValue
    }

    func elementValue(_ attribute: String) -> AXUIElement? {
        guard let value = rawValue(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    func elementsValue(_ attribute: String) -> [AXUIElement] {
        guard let value = rawValue(attribute), CFGetTypeID(value) == CFArrayGetTypeID() else { return [] }
        return (value as? [AXUIElement]) ?? []
    }

    func pointValue(_ attribute: String) -> CGPoint? {
        guard let value = axValue(attribute), AXValueGetType(value) == .cgPoint else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value, .cgPoint, &point) ? point : nil
    }

    func sizeValue(_ attribute: String) -> CGSize? {
        guard let value = axValue(attribute), AXValueGetType(value) == .cgSize else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value, .cgSize, &size) ? size : nil
    }

    private func axValue(_ attribute: String) -> AXValue? {
        guard let value = rawValue(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeBitCast(value, to: AXValue.self)
    }

    // MARK: Frame

    /// Position + size of the element (AX space), when both are available.
    var frame: CGRect? {
        guard let origin = pointValue(kAXPositionAttribute),
              let size = sizeValue(kAXSizeAttribute) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    // MARK: Setters

    @discardableResult
    func setValue(_ attribute: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(self, attribute as CFString, value) == .success
    }

    @discardableResult
    func setPoint(_ attribute: String, _ point: CGPoint) -> Bool {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return false }
        return setValue(attribute, value)
    }

    @discardableResult
    func setSize(_ attribute: String, _ size: CGSize) -> Bool {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return false }
        return setValue(attribute, value)
    }

    func isSettable(_ attribute: String) -> Bool {
        var settable: DarwinBoolean = false
        let error = AXUIElementIsAttributeSettable(self, attribute as CFString, &settable)
        return error == .success && settable.boolValue
    }

    var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(self, &pid) == .success ? pid : nil
    }
}
