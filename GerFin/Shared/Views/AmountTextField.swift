import SwiftUI
import UIKit

struct AmountTextField: UIViewRepresentable {
    @Binding var text: String
    let wholeOnly: Bool
    let identifier: String
    let focusOnAppear: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, wholeOnly: wholeOnly)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.font = Self.font
        field.textAlignment = .center
        field.adjustsFontSizeToFitWidth = true
        field.minimumFontSize = 17
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.smartInsertDeleteType = .no
        field.placeholder = AmountInput.display("0")
        field.accessibilityIdentifier = identifier
        field.keyboardType = wholeOnly ? .numberPad : .decimalPad
        field.text = AmountInput.display(text)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if focusOnAppear {
            Task { @MainActor in field.becomeFirstResponder() }
        }
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.text = $text
        context.coordinator.wholeOnly = wholeOnly
        let isEnabled = context.environment.isEnabled
        field.isEnabled = isEnabled
        field.textColor = isEnabled ? .label : .secondaryLabel
        let keyboard: UIKeyboardType = wholeOnly ? .numberPad : .decimalPad
        if field.keyboardType != keyboard {
            field.keyboardType = keyboard
            if field.isFirstResponder { field.reloadInputViews() }
        }
        let grouped = AmountInput.display(text)
        if field.text != grouped { field.text = grouped }
    }

    private static var font: UIFont {
        let base = UIFont.systemFont(ofSize: 34, weight: .bold)
        guard let rounded = base.fontDescriptor.withDesign(.rounded) else { return base }
        return UIFont(descriptor: rounded, size: 34)
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var text: Binding<String>
        var wholeOnly: Bool

        init(text: Binding<String>, wholeOnly: Bool) {
            self.text = text
            self.wholeOnly = wholeOnly
        }

        func textField(
            _ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String
        ) -> Bool {
            let current = textField.text ?? ""
            guard let bounds = Range(range, in: current) else { return false }
            let lower = current.distance(from: current.startIndex, to: bounds.lowerBound)
            let upper = current.distance(from: current.startIndex, to: bounds.upperBound)
            guard
                let edit = AmountEdit.make(
                    display: current, range: lower..<upper, replacement: string, wholeOnly: wholeOnly)
            else { return false }
            textField.text = edit.display
            if let caret = textField.position(from: textField.beginningOfDocument, offset: edit.caret) {
                textField.selectedTextRange = textField.textRange(from: caret, to: caret)
            }
            text.wrappedValue = edit.raw
            return false
        }
    }
}
