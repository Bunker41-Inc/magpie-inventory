import UIKit

/// Minimal transient banner for "needs attention" results from offline replay.
@MainActor
enum Banner {
    static func show(_ text: String, in window: UIWindow?) {
        guard let window else { return }
        let label = PaddedLabel()
        label.text = text
        label.numberOfLines = 0
        label.textColor = .white
        label.backgroundColor = AppConfig.themeColor
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.layer.cornerRadius = 12
        label.clipsToBounds = true
        label.accessibilityTraits = .staticText
        label.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: window.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: window.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            label.topAnchor.constraint(equalTo: window.safeAreaLayoutGuide.topAnchor, constant: 8),
        ])
        UIAccessibility.post(notification: .announcement, argument: text)
        label.alpha = 0
        UIView.animate(withDuration: 0.25) { label.alpha = 1 }
        UIView.animate(withDuration: 0.25, delay: 5, options: []) { label.alpha = 0 } completion: { _ in label.removeFromSuperview() }
    }

    private final class PaddedLabel: UILabel {
        override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14))) }
        override var intrinsicContentSize: CGSize {
            let s = super.intrinsicContentSize
            return CGSize(width: s.width + 28, height: s.height + 20)
        }
    }
}
