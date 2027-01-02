import SwiftUI

/// Fits the 390×844 stage to a screen with the ground just above the tab bar. Sky and forest fill the rest.
struct ClearingLayout: Equatable {
    /// Where the tab bar's top edge falls on the stage, and the highest a ship reaches.
    private static let floor: CGFloat = 758
    private static let crown: CGFloat = 244
    private static let titleHeight: CGFloat = 58

    let size: CGSize
    let scale: CGFloat
    let origin: CGPoint

    init(size: CGSize, safeTop: CGFloat, tabTop: CGFloat) {
        self.size = size
        let tall = (tabTop - safeTop - Self.titleHeight) / (Self.floor - Self.crown)
        scale = max(0.1, min(size.width / ClearingStage.size.width, tall))
        origin = CGPoint(x: (size.width - ClearingStage.size.width * scale) / 2, y: tabTop - Self.floor * scale)
    }

    var bounds: CGRect {
        CGRect(x: -origin.x / scale, y: -origin.y / scale, width: size.width / scale, height: size.height / scale)
    }

    func stage(_ point: CGPoint) -> CGPoint { CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale) }

    func view(_ point: CGPoint) -> CGPoint { CGPoint(x: origin.x + point.x * scale, y: origin.y + point.y * scale) }
}

/// The clearing itself: one canvas, with real buttons over the ships and the pad.
struct ClearingView: View {
    let stage: ClearingStage
    let layout: ClearingLayout
    let ships: [ClearingStage.Ship]
    /// Bumped whenever the stage is changed from outside, so a paused canvas redraws.
    let revision: Int
    let paused: Bool
    let calm: Bool
    var onShip: (String) -> Void
    var onPad: () -> Void
    var onFriend: (String) -> Void
    var onGround: () -> Void

    @State private var page = 0
    @State private var touch: Touch?
    /// Set once this touch has picked someone up, so it ticks only once.
    @State private var carrying = false
    @GestureState private var touching = false

    private enum Touch { case alien, ground, paging }

    var body: some View {
        ZStack(alignment: .topLeading) {
            canvas
            shipButtons
            padButton
            if stage.pageCount > 1 { pageControl }
        }
        .onChange(of: revision) { _, _ in page = stage.page }
    }

    private var canvas: some View {
        TimelineView(.animation(minimumInterval: calm ? 1.0 / 15 : 1.0 / 60, paused: paused)) { timeline in
            Canvas { context, _ in
                // Reading these redraws a paused canvas when they change.
                _ = (revision, page)
                stage.advance(to: timeline.date)
                context.translateBy(x: layout.origin.x, y: layout.origin.y)
                context.scaleBy(x: layout.scale, y: layout.scale)
                stage.draw(in: context, bounds: layout.bounds)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($touching) { _, active, _ in active = true }
                .onChanged(moved)
                .onEnded(ended)
        )
        // The system can take a touch away without ending the gesture.
        .onChange(of: touching) { _, active in
            guard !active else { return }
            DispatchQueue.main.async {
                guard let lost = touch else { return }
                touch = nil
                carrying = false
                if lost == .paging { turnPage(0) } else { stage.touchEnded(cancelled: true) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Aliens playing in a forest clearing")
        .accessibilityChildren { aliens }
    }

    private func moved(_ value: DragGesture.Value) {
        if touch == nil {
            touch = stage.touchBegan(at: layout.stage(value.startLocation)) ? .alien : .ground
            if touch == .alien { Haptics.press() }
        }
        switch touch {
        case .alien:
            if stage.touchMoved(to: layout.stage(value.location)) {
                if !carrying { Haptics.tick() }
                carrying = true
                onGround()
            }
        case .ground:
            // Sideways across the back row turns the page of ships.
            let across = value.translation.width
            if layout.stage(value.startLocation).y < 460, abs(across) > 12, abs(across) > abs(value.translation.height) {
                touch = .paging
            }
        case .paging:
            stage.dragPages(by: value.translation.width / layout.scale)
        case nil: break
        }
    }

    private func ended(_ value: DragGesture.Value) {
        let was = touch
        touch = nil
        carrying = false
        if let boarding = stage.boardingID, stage.phase == .boarding || stage.phase == .entering {
            stage.board(boarding)
            return
        }
        switch was {
        case .paging: turnPage(value.predictedEndTranslation.width / layout.scale)
        case .alien:
            switch stage.touchEnded() {
            case .friend(let id): onFriend(id)
            case .me: onGround()
            case .none, .ground, .carried: break
            }
        case .ground:
            if hypot(value.translation.width, value.translation.height) < 10 { onGround() }
        case nil: break
        }
    }

    private func turnPage(_ throwDistance: CGFloat) {
        stage.endPageDrag(throwDistance: throwDistance)
        if stage.page != page { Haptics.tick() }
        page = stage.page
    }

    private var aliens: some View {
        VStack {
            ForEach(stage.actors.filter { $0.mode != .leave }, id: \.id) { actor in
                let mine = actor.id == stage.meID
                Button(mine ? "Poke \(actor.name)" : actor.name) {
                    stage.poke(actor)
                    if mine { onGround() } else { onFriend(actor.id) }
                }
                .accessibilityIdentifier(mine ? "friend-me" : "friend-\(actor.name)")
            }
        }
        // They share out the grass, so touch exploring still finds the title, ships, pad and tabs.
        .padding(.top, layout.view(CGPoint(x: 0, y: 462)).y)
        .padding(.bottom, max(0, layout.size.height - layout.view(CGPoint(x: 0, y: 740)).y))
        .padding(.trailing, max(0, layout.size.width - layout.view(CGPoint(x: 262, y: 0)).x))
    }

    // MARK: Buttons

    /// Only the ships on screen, where they rest. A swipe that starts on one turns the page.
    private var shipButtons: some View {
        ForEach(Array(ships.enumerated()), id: \.element.id) { index, ship in
            if index / ClearingStage.shipsPerPage == page {
                let spot = ClearingStage.shipSpots[index % ClearingStage.shipsPerPage]
                Button {
                    if stage.phase == .out || stage.phase == .returning { Haptics.thud() }
                    onShip(ship.id)
                } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(SquishButtonStyle())
                .frame(width: 112 * layout.scale, height: 150 * layout.scale)
                .highPriorityGesture(
                    DragGesture(minimumDistance: 12, coordinateSpace: .global)
                        .onChanged { stage.dragPages(by: $0.translation.width / layout.scale) }
                        .onEnded { turnPage($0.predictedEndTranslation.width / layout.scale) }
                )
                .accessibilityLabel(shipLabel(ship))
                .accessibilityIdentifier("ship-\(ship.name)")
                .position(layout.view(CGPoint(x: spot.x, y: spot.y - 43)))
            }
        }
    }

    private func shipLabel(_ ship: ClearingStage.Ship) -> String {
        "Open \(ship.name)" + (ship.lights ? ", open poll" : "") + (ship.flag ? ", plan coming up" : "")
    }

    private var padButton: some View {
        Button(action: onPad) {
            Color.clear.contentShape(Ellipse())
        }
        .buttonStyle(SquishButtonStyle())
        .frame(width: 104 * layout.scale, height: max(44, 60 * layout.scale))
        .accessibilityLabel("Add a crew")
        .accessibilityIdentifier("crew-pad")
        .position(layout.view(stage.padSpot))
    }

    /// The dots are drawn on the canvas; this lets VoiceOver turn the page.
    private var pageControl: some View {
        Color.clear
            .frame(width: 120, height: 24)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel("Crew ships")
            .accessibilityValue("Page \(page + 1) of \(stage.pageCount)")
            .accessibilityAdjustableAction { direction in
                stage.show(page: page + (direction == .increment ? 1 : -1))
                if stage.page != page { Haptics.tick() }
                page = stage.page
            }
            .position(layout.view(CGPoint(x: ClearingStage.size.width / 2, y: 448)))
    }
}
