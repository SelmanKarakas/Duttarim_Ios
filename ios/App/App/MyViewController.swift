import UIKit
import Capacitor

class MyViewController: CAPBridgeViewController {
    private var launchOverlay: UIView?
    private var launchArtwork: UIView?
    private var launchBackground: UIImageView?
    /// Soft turquoise glows that keep spreading from behind the card.
    private var launchWaves: [UIView] = []
    /// Card bounds in the 884 x 1780 splash master: its inside edge, no shadow.
    private let cardRect = CGRect(x: 279, y: 624, width: 327, height: 333)
    private var launchStarted = false
    private var allowsNoteRotation = false
    private var appearancePreference = "system"

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        if allowsNoteRotation {
            return UIDevice.current.userInterfaceIdiom == .pad ? .all : .allButUpsideDown
        }
        return .portrait
    }

    func setNoteRotationAllowed(_ allowed: Bool) {
        allowsNoteRotation = allowed
        if #available(iOS 16.0, *) {
            setNeedsUpdateOfSupportedInterfaceOrientations()
            if let scene = view.window?.windowScene {
                let mask: UIInterfaceOrientationMask = allowed ? supportedInterfaceOrientations : .portrait
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
            }
        } else {
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }

    func setAppearance(_ preference: String, dark: Bool) {
        appearancePreference = preference
        let style: UIUserInterfaceStyle = preference == "system" ? .unspecified : (dark ? .dark : .light)
        overrideUserInterfaceStyle = style
        view.window?.overrideUserInterfaceStyle = style
        updateBackground(traitCollection.userInterfaceStyle == .dark)
    }

    private func updateBackground(_ dark: Bool) {
        let background = UIColor(red: dark ? 18.0 / 255.0 : 246.0 / 255.0,
                                 green: dark ? 23.0 / 255.0 : 247.0 / 255.0,
                                 blue: dark ? 30.0 / 255.0 : 245.0 / 255.0,
                                 alpha: 1.0)
        view.window?.backgroundColor = background
        view.backgroundColor = background
        webView?.backgroundColor = background
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if appearancePreference == "system" {
            updateBackground(traitCollection.userInterfaceStyle == .dark)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        let overlay = UIView(frame: view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = .clear

        let launchImage = UIImageView(frame: overlay.bounds)
        launchImage.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        launchImage.image = UIImage(named: "SplashBackground")
        launchImage.contentMode = .scaleAspectFill
        launchImage.clipsToBounds = true
        overlay.addSubview(launchImage)

        view.addSubview(overlay)
        launchOverlay = overlay
        launchBackground = launchImage
        let turquoise = UIColor(red: 48.0 / 255.0, green: 196.0 / 255.0, blue: 196.0 / 255.0, alpha: 1)
        for _ in 0..<3 {
            let wave = UIView()
            let glow = CAGradientLayer()
            glow.type = .radial
            glow.colors = [turquoise.withAlphaComponent(0.30).cgColor,
                           turquoise.withAlphaComponent(0.18).cgColor,
                           turquoise.withAlphaComponent(0).cgColor]
            glow.locations = [0, 0.5, 1]
            glow.startPoint = CGPoint(x: 0.5, y: 0.5)
            glow.endPoint = CGPoint(x: 1, y: 1)
            wave.layer.addSublayer(glow)
            wave.layer.opacity = 0
            overlay.addSubview(wave)
            launchWaves.append(wave)
        }
        if let source = UIImage(named: "Splash", in: nil, compatibleWith: traitCollection)?.cgImage {
            let k = CGFloat(source.width) / 884
            let rect = CGRect(x: cardRect.minX * k, y: cardRect.minY * k,
                              width: cardRect.width * k, height: cardRect.height * k).integral
            if let crop = source.cropping(to: rect) {
                let card = UIView()
                let image = UIImageView(image: UIImage(cgImage: crop))
                image.contentMode = .scaleToFill
                image.clipsToBounds = true
                image.tag = 401
                card.addSubview(image)
                // Soft shadow, sized in layout; darker in dark mode.
                let dark = traitCollection.userInterfaceStyle == .dark
                card.layer.shadowColor = dark ? UIColor.black.cgColor
                    : UIColor(red: 24.0 / 255.0, green: 40.0 / 255.0, blue: 56.0 / 255.0, alpha: 1).cgColor
                card.layer.shadowOpacity = dark ? 0.42 : 0.13
                overlay.addSubview(card)
                launchArtwork = card
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let overlay = launchOverlay, let card = launchArtwork,
              card.transform == .identity, let source = UIImage(named: "Splash") else { return }
        let scale = max(overlay.bounds.width / source.size.width, overlay.bounds.height / source.size.height)
        let width = source.size.width * scale, height = source.size.height * scale
        let unit = width / 884
        card.frame = CGRect(x: (overlay.bounds.width - width) / 2 + cardRect.minX * unit,
                            y: (overlay.bounds.height - height) / 2 + cardRect.minY * unit,
                            width: cardRect.width * unit, height: cardRect.height * unit)
        let radius = card.bounds.width * 0.20
        if let image = card.viewWithTag(401) {
            image.frame = card.bounds
            image.layer.cornerRadius = radius
        }
        card.layer.shadowPath = UIBezierPath(roundedRect: card.bounds, cornerRadius: radius).cgPath
        card.layer.shadowRadius = 17 * unit
        card.layer.shadowOffset = CGSize(width: 0, height: 12 * unit)
        let size = card.bounds.width * 1.5
        for wave in launchWaves {
            wave.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            wave.center = card.center
            wave.layer.sublayers?.first?.frame = wave.bounds
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        guard !launchStarted, let overlay = launchOverlay else { return }
        let artwork = launchArtwork ?? overlay
        launchStarted = true
        if !UIAccessibility.isReduceMotionEnabled {
            let now = CACurrentMediaTime()
            for (index, wave) in launchWaves.enumerated() {
                let opacity = CAKeyframeAnimation(keyPath: "opacity")
                opacity.values = [0, 1, 0]
                opacity.keyTimes = [0, 0.18, 1]
                let scale = CAKeyframeAnimation(keyPath: "transform.scale")
                scale.values = [0.55, 0.8, 2.1]
                scale.keyTimes = [0, 0.18, 1]
                let group = CAAnimationGroup()
                group.animations = [opacity, scale]
                group.duration = 2.4
                group.repeatCount = .infinity
                group.beginTime = now + Double(index) * 0.8
                group.fillMode = .backwards
                group.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.6, 0.35, 1)
                wave.layer.add(group, forKey: "wave")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self, weak overlay, weak artwork] in
            guard let self, let overlay, let artwork, overlay.superview != nil else { return }
            let finish = {
                overlay.removeFromSuperview()
                self.launchOverlay = nil
                self.launchArtwork = nil
                self.launchBackground = nil
                self.launchWaves = []
            }
            if UIAccessibility.isReduceMotionEnabled {
                UIView.animate(withDuration: 0.18, animations: { overlay.alpha = 0 }, completion: { _ in finish() })
                return
            }
            // The waves keep spreading; the card fades, then the whole splash gives way to the app.
            UIView.animate(withDuration: 0.42, delay: 0, options: [.curveEaseIn], animations: {
                artwork.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
                artwork.alpha = 0
            })
            UIView.animate(withDuration: 0.42, delay: 0.38, options: [.curveEaseInOut], animations: {
                overlay.alpha = 0
            }, completion: { _ in finish() })
        }
    }

    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(DutarTunerPlugin())

        webView?.isOpaque = false
        setAppearance("system", dark: traitCollection.userInterfaceStyle == .dark)
    }
}
