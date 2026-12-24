import SwiftUI
import UIKit

/// Filled text field with leading icon, optional reveal toggle and an error line.
struct FormField: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    @Binding private var text: String
    private let error: FieldError?
    private let identifier: String
    private let isSecure: Bool
    private let contentType: UITextContentType?
    private let keyboard: UIKeyboardType

    @State private var isRevealed = false
    @FocusState private var isFocused: Bool

    init(
        _ title: LocalizedStringKey,
        systemImage: String,
        text: Binding<String>,
        error: FieldError?,
        identifier: String,
        isSecure: Bool = false,
        contentType: UITextContentType? = nil,
        keyboard: UIKeyboardType = .default
    ) {
        self.title = title
        self.systemImage = systemImage
        _text = text
        self.error = error
        self.identifier = identifier
        self.isSecure = isSecure
        self.contentType = contentType
        self.keyboard = keyboard
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                input
                    .textContentType(contentType)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(isSecure || keyboard == .emailAddress ? .never : .words)
                    .autocorrectionDisabled()
                    .focused($isFocused)
                    .accessibilityIdentifier(identifier)
                if isSecure {
                    Button {
                        isRevealed.toggle()
                    } label: {
                        Image(systemName: isRevealed ? "eye" : "eye.slash")
                    }
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(isRevealed ? Text("auth.hidePassword") : Text("auth.showPassword"))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(AppColors.fieldFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(
                        error == nil ? AppColors.primary : AppColors.expense,
                        lineWidth: isFocused || error != nil ? 2 : 0)
            }

            if let error {
                Text(error.message)
                    .font(.caption)
                    .foregroundStyle(AppColors.expense)
            }
        }
    }

    @ViewBuilder
    private var input: some View {
        if isSecure && !isRevealed {
            SecureField(title, text: $text)
        } else {
            TextField(title, text: $text)
        }
    }
}
