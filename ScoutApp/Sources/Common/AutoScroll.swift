#if DEBUG
import UIKit

/// Simulator recordings only (-scoutAutoScroll 1): after the page has loaded, scrolls the page on
/// screen slowly, the way a person reads it (a smooth move, a pause, another move), so the
/// Instagram clips show the app moving. Never in TestFlight or App Store builds.
@MainActor
enum AutoScroll {
    static func startIfAsked() {
        let d = UserDefaults.standard
        guard d.bool(forKey: "scoutAutoScroll") else { return }
        let wait = d.object(forKey: "scoutScrollDelay") == nil ? 6 : d.double(forKey: "scoutScrollDelay")
        let step = d.object(forKey: "scoutScrollStep") == nil ? 380 : d.double(forKey: "scoutScrollStep")
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(wait))
            Runner(step: step).run()
        }
    }

    private final class Runner {
        let step: CGFloat
        var view: UIScrollView?
        var from: CGFloat = 0, to: CGFloat = 0, began: CFTimeInterval = 0
        var link: CADisplayLink?
        static var current: Runner?
        init(step: Double) { self.step = step }

        func run() {
            Runner.current = self
            next()
        }

        /// The biggest scrolling page on screen that can still go down
        func page() -> UIScrollView? {
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            var best: (UIScrollView, CGFloat)?
            func walk(_ v: UIView) {
                if let s = v as? UIScrollView, !s.isHidden, s.window != nil, s.isScrollEnabled,
                   s.contentSize.height > s.bounds.height + 40,
                   s.contentOffset.y < s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom - 10 {
                    let shown = s.convert(s.bounds, to: nil).intersection(s.window!.bounds)
                    let area = shown.isNull ? 0 : shown.width * shown.height
                    if area > (best?.1 ?? 0) { best = (s, area) }
                }
                v.subviews.forEach(walk)
            }
            windows.filter { !$0.isHidden }.forEach(walk)
            return best?.0
        }

        func next() {
            guard let s = page() else { return }
            view = s
            let maxY = s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom
            from = s.contentOffset.y
            to = min(maxY, from + step)
            began = CACurrentMediaTime()
            link = CADisplayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        }

        @objc func tick() {
            guard let s = view else { return }
            let t = min(1, (CACurrentMediaTime() - began) / 1.1)
            let e = t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
            s.contentOffset.y = from + (to - from) * e
            if t >= 1 {
                link?.invalidate(); link = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.0))
                    self.next()
                }
            }
        }
    }
}
#endif
