import SwiftUI
import TrueAngleCore

/// First-run welcome tour: what the three tabs do, what is free, and the privacy promise.
/// It never requests a permission itself; the camera prompt appears later, in context.
struct OnboardingView: View {
    private struct Page: Identifiable {
        let id: Int
        let symbol: String
        let title: LocalizedStringKey
        let message: LocalizedStringKey
    }

    private let pages: [Page] = [
        Page(
            id: 0,
            symbol: "camera.viewfinder",
            title: "Measure any angle",
            message: "Point the camera at a corner, a roof or a piece of furniture. Rotate the protractor overlay, tap to freeze the frame, and read the angle in degrees. Free, always."
        ),
        Page(
            id: 1,
            symbol: "photo.on.rectangle.angled",
            title: "Measure from a photo",
            message: "Pick a photo, drag three points and get the angle with a magnifier for precise placement. Your first 3 photo measurements are free, and the built-in sample photo never counts."
        ),
        Page(
            id: 2,
            symbol: "lock.shield",
            title: "Private by design",
            message: "TrueAngle has no accounts, ads or analytics, and works fully offline. Camera frames and photos stay on your iPhone. The camera is only used while you measure."
        ),
    ]

    @State private var flow = OnboardingFlow(pageCount: 3)
    let onFinish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if !flow.isLastPage {
                    Button("Skip", action: onFinish)
                        .padding()
                        .accessibilityIdentifier("onboarding.skip")
                }
            }
            .frame(height: 52)

            TabView(selection: pageBinding) {
                ForEach(pages) { page in
                    pageView(page).tag(page.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if flow.advance() {
                    onFinish()
                }
            } label: {
                Text(flow.isLastPage ? "Get Started" : "Next")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .accessibilityIdentifier("onboarding.next")
        }
        .background(Color(.systemBackground))
    }

    private var pageBinding: Binding<Int> {
        Binding(get: { flow.index }, set: { flow.select($0) })
    }

    private func pageView(_ page: Page) -> some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: page.symbol)
                .font(.system(size: 76, weight: .regular))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(page.title)
                .font(.title.bold())
                .multilineTextAlignment(.center)
            Text(page.message)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Spacer()
            Spacer()
        }
        .padding(.bottom, 40)
        .accessibilityElement(children: .combine)
    }
}
