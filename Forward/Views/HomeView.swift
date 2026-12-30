//
//  HomeView.swift
//  Forward
//
//  Created by Hoang Nguyen on 12/5/25.
//

import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.self) private var environment
    @StateObject private var viewModel: EventListViewModel
    @State private var duoTitleSize: CGSize = .zero
    @State private var navigationPath: [Event] = []
    @State private var isEditingEvent = false
    @State private var isShowingRecovery = false
    @Binding private var pendingWidgetRoute: WidgetRoute?
    private let topAnchorID = "topAnchor"
    @ScaledMetric(relativeTo: .title3) private var duoSymbolSize: CGFloat = 20
    private let duoActionSize: CGFloat = 48
    private let duoActionSpacing: CGFloat = 4
    private let duoGlassPadding: CGFloat = 2
    private let duoEdgePadding: CGFloat = 12
    private let headerHorizontalPadding: CGFloat = 24
    private let duoTitleBottomPadding: CGFloat = 8
    private let homeBackground = Color(red: 0.97, green: 0.97, blue: 0.98)
    
    private let legacy: LegacyEventRecovery?

    init(
        modelContext: ModelContext,
        legacy: LegacyEventRecovery? = nil,
        pendingWidgetRoute: Binding<WidgetRoute?> = .constant(nil),
        fetchList: @escaping (ModelContext, FetchDescriptor<Event>) throws -> [Event] = { try $0.fetch($1) }
    ) {
        self.legacy = legacy
        _pendingWidgetRoute = pendingWidgetRoute
        _viewModel = StateObject(wrappedValue: EventListViewModel(modelContext: modelContext, fetchList: fetchList))
    }
    
    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollViewReader { proxy in
                GeometryReader { geometry in
                    homeContent(scrollProxy: proxy, safeGeometry: geometry)
                }
                .accessibilityHidden(viewModel.showingCreateEvent)
            }
            .sheet(isPresented: $viewModel.showingCreateEvent) {
                CreateEventView(
                    viewModel: viewModel,
                    onClose: { viewModel.showingCreateEvent = false }
                )
                .presentationSizing(.form)
                .presentationBackground(Color(.systemBackground))
                .interactiveDismissDisabled()
            }
            .alert("Delete Event", isPresented: Binding(
                get: { viewModel.pendingDeletion != nil },
                // Alert actions own cancellation/consumption, regardless of dismissal write order.
                set: { _ in }
            ), presenting: viewModel.pendingDeletion) { target in
                Button("Cancel", role: .cancel) {
                    viewModel.cancelDelete()
                }
                Button("Delete", role: .destructive) {
                    viewModel.deleteConfirmedEvent(target)
                }
            } message: { target in
                Text(target.message)
            }
            .onAppear {
                viewModel.archivePastEvents()
            }
            .navigationDestination(for: Event.self) { event in
                EventDetailView(event: event, saveEdit: viewModel.saveEdit) { isEditingEvent = $0 }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .onChange(of: pendingWidgetRoute, initial: true) { openPendingWidgetRoute() }
        .onChange(of: canOpenWidgetRoute) { openPendingWidgetRoute() }
        .onChange(of: navigationPath.isEmpty) { _, isHome in
            if isHome { isEditingEvent = false }
        }
    }

    private var canOpenWidgetRoute: Bool {
        !viewModel.showingCreateEvent && viewModel.pendingDeletion == nil && !viewModel.isSelectionMode
            && !isEditingEvent && !isShowingRecovery
    }

    private func openPendingWidgetRoute() {
        guard canOpenWidgetRoute, let route = pendingWidgetRoute else { return }
        pendingWidgetRoute = nil
        switch route {
        case .home:
            navigationPath = []
        case .add:
            navigationPath = []
            viewModel.showingCreateEvent = true
        case .event(let id):
            if let event = Self.widgetEvent(id: id, in: modelContext) {
                navigationPath = [event]
            } else {
                navigationPath = []
            }
        }
    }

    static func widgetEvent(id: UUID, in context: ModelContext) -> Event? {
        var descriptor = FetchDescriptor<Event>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 2
        descriptor.includePendingChanges = false
        guard let matches = try? context.fetch(descriptor), matches.count == 1 else { return nil }
        return matches.first
    }

    private func homeContent(scrollProxy: ScrollViewProxy, safeGeometry: GeometryProxy) -> some View {
        let usesDuoToolbar = usesDuoHomeToolbar
        let insets = safeGeometry.safeAreaInsets
        let displayWidth = safeGeometry.size.width + insets.leading + insets.trailing
        let displayHeight = safeGeometry.size.height + insets.top + insets.bottom
        let compactHeader = isUnfoldedDuoHome && displayHeight > displayWidth
        let expandsLandscapeList = isUnfoldedDuoHome && displayWidth > displayHeight
        let isLeftToRight = environment.layoutDirection == .leftToRight
        let rightEdge: Edge.Set = isLeftToRight ? .trailing : .leading
        let alignment: Alignment = isLeftToRight ? .bottomTrailing : .bottomLeading
        let usesFoldedCorner = usesDuoToolbar && environment.horizontalSizeClass == .compact
        let rightInset = usesFoldedCorner || expandsLandscapeList ? (isLeftToRight ? insets.trailing : insets.leading) : 0
        let foldedInset = usesFoldedCorner ? rightInset : 0
        let landscapeInset = expandsLandscapeList ? rightInset : 0
        var extendedEdges: Edge.Set = rightInset > 0 ? rightEdge : []
        if compactHeader { extendedEdges.insert(.top) }

        return GeometryReader { display in
            let edgePadding = duoEdgePadding + toolbarCornerClearance(in: display, rightInset: rightInset)
            let rightReservation = usesDuoToolbar ? max(0, duoToolbarWidth + edgePadding - foldedInset) : 0
            let listWidth = safeGeometry.size.width + landscapeInset - rightReservation
            let usesCompactRows = usesDuoToolbar && listWidth < 375
            let topInset = compactHeader ? max(0, safeGeometry.frame(in: .global).minY - display.frame(in: .global).minY) : 0
            let raisesTitle = compactHeader && canRaiseDuoTitle(in: display, topInset: topInset)
            // Keep the gutter in the scroll view's touch area while preserving the card inset.
            let scrollGutter = expandsLandscapeList ? rightReservation : 0

            ZStack(alignment: alignment) {
                VStack(spacing: 0) {
                    headerView(scrollProxy: scrollProxy, usesDuoHomeToolbar: usesDuoToolbar,
                               compactHeader: compactHeader, topInset: topInset, raisesTitle: raisesTitle)
                        .safeAreaPadding(rightEdge, landscapeInset)
                    ZStack {
                        eventScrollView(usesDuoToolbar: usesDuoToolbar, usesCompactRows: usesCompactRows,
                                        topInset: compactHeader ? 6 : 16)
                            .contentMargins(rightEdge, scrollGutter, for: .scrollContent)
                            .contentMargins(rightEdge, scrollGutter, for: .scrollIndicators)
                            .id(viewModel.filter)
                    }
                    .keyframeAnimator(initialValue: 1.0, trigger: viewModel.filter) { [reduceMotion] list, opacity in
                        list.opacity(reduceMotion ? 1 : opacity)
                    } keyframes: { _ in
                        MoveKeyframe(0.65)
                        CubicKeyframe(1.0, duration: 0.20)
                    }
                    .overlay(alignment: .bottom) {
                        toastOverlay
                            .padding(rightEdge, scrollGutter)
                    }
                    .padding(rightEdge, rightReservation - scrollGutter)
                }
                .safeAreaPadding(rightEdge, foldedInset)

                if usesDuoToolbar {
                    duoHomeToolbar
                        .padding(rightEdge, edgePadding)
                        .padding(.bottom, duoEdgePadding)
                }
            }
            .background {
                homeBackground.ignoresSafeArea()
            }
        }
        .ignoresSafeArea(.container, edges: extendedEdges)
    }

    private func canRaiseDuoTitle(in display: GeometryProxy, topInset: CGFloat) -> Bool {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            let x = environment.layoutDirection == .leftToRight
                ? headerHorizontalPadding
                : display.size.width - headerHorizontalPadding - duoTitleSize.width
            let titleFrame = CGRect(x: x, y: topInset - duoTitleBottomPadding - duoTitleSize.height,
                                    width: duoTitleSize.width, height: duoTitleSize.height)
            let topBand = CGRect(x: headerHorizontalPadding, y: 6,
                                 width: display.size.width - 2 * headerHorizontalPadding, height: max(0, topInset - 6))
            guard !titleFrame.isEmpty, topBand.contains(titleFrame) else { return false }

            let regions = display.reservedRegions(kind: .occlusion, layoutDirectionBehavior: .fixed)
                + display.reservedRegions(kind: .division, layoutDirectionBehavior: .fixed)
            return !regions.contains { region in
                let margins = region.margins
                let clearance = CGRect(x: region.frame.minX - margins.leading,
                                       y: region.frame.minY - margins.top,
                                       width: region.frame.width + margins.leading + margins.trailing,
                                       height: region.frame.height + margins.top + margins.bottom)
                return clearance.intersects(titleFrame)
            }
        }
        #endif
        return false
    }

    private func toolbarCornerClearance(in display: GeometryProxy, rightInset: CGFloat) -> CGFloat {
        guard rightInset > 0 else { return 0 }

        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            let toolbarFrame = CGRect(
                x: display.size.width - duoToolbarWidth - duoEdgePadding,
                y: display.size.height - duoToolbarHeight - duoEdgePadding,
                width: duoToolbarWidth,
                height: duoToolbarHeight
            )
            let occlusions = display.reservedRegions(kind: .occlusion, layoutDirectionBehavior: .fixed)
            if !occlusions.contains(where: { $0.frame.intersects(toolbarFrame) }) { return 0 }
        }
        #endif
        return rightInset
    }

    private func eventScrollView(usesDuoToolbar: Bool, usesCompactRows: Bool, topInset: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                // Keep the header's scroll target at a non-lazy content origin.
                Color.clear
                    .frame(height: 0)
                    .id(topAnchorID)

                LazyVStack(spacing: 16) {
                    if let legacy {
                        EventStorageRecoveryView(reader: legacy) { isShowingRecovery = $0 }
                            .tint(.indigo)
                    }
                    eventList(usesDuoToolbar: usesDuoToolbar, usesCompactRows: usesCompactRows)
                }
                .padding(.top, topInset)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
    }

    private var usesDuoHomeToolbar: Bool {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return false }

        #if compiler(>=6.4)
        let supportsSideBar = if #available(iOS 27.1, *) {
            environment.toolbarVerticalEdge != nil
        } else {
            false
        }
        #else
        let supportsSideBar = false
        #endif

        return supportsSideBar || isUnfoldedDuoHome
    }

    private var isUnfoldedDuoHome: Bool {
        UIDevice.current.userInterfaceIdiom == .phone &&
            environment.horizontalSizeClass == .regular && environment.verticalSizeClass == .regular
    }

    // MARK: - Toast Overlay
    private var toastOverlay: some View {
        Group {
            if let toast = viewModel.toast {
                ToastBannerView(toast: toast)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 28)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(2)
            }
        }
    }
    
    // MARK: - Header View
    private func headerView(scrollProxy: ScrollViewProxy, usesDuoHomeToolbar: Bool, compactHeader: Bool,
                            topInset: CGFloat, raisesTitle: Bool) -> some View {
        Group {
            if compactHeader {
                compactDuoHeaderContent(scrollProxy: scrollProxy, topInset: topInset, raisesTitle: raisesTitle)
            } else {
                standardHeaderContent(scrollProxy: scrollProxy, usesDuoHomeToolbar: usesDuoHomeToolbar)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LinearGradient(
                colors: [
                    Color(red: 0.45, green: 0.40, blue: 0.95),
                    Color(red: 0.65, green: 0.35, blue: 0.90)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .clipShape(
                RoundedCornerShape(corners: [.bottomLeft, .bottomRight], radius: 16)
            )
            .ignoresSafeArea(edges: [.top, .horizontal])
        }
    }

    private func standardHeaderContent(scrollProxy: ScrollViewProxy, usesDuoHomeToolbar: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                if usesDuoHomeToolbar {
                    appTitle(scrollProxy: scrollProxy, wraps: true, alignment: .center)
                        .accessibilitySortPriority(2)
                        .frame(maxWidth: .infinity)
                        .foregroundStyle(.white)
                } else {
                    headerWithActions(scrollProxy: scrollProxy)
                    if viewModel.isSelectionMode {
                        selectionCount
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 2)

            eventListTabs()
        }
    }

    private func headerWithActions(scrollProxy: ScrollViewProxy) -> some View {
        StableHeaderLayout(spacing: 8) {
            appTitle(scrollProxy: scrollProxy)
                .accessibilitySortPriority(2)
            leadingHeaderAction
                .accessibilitySortPriority(3)
            trailingHeaderActions
            maximumLeadingAction
                .hidden()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            maximumTrailingActions
                .hidden()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.white)
    }

    private func compactDuoHeaderContent(scrollProxy: ScrollViewProxy, topInset: CGFloat, raisesTitle: Bool) -> some View {
        VStack(spacing: 0) {
            if raisesTitle {
                appTitle(scrollProxy: scrollProxy)
                    .accessibilitySortPriority(2)
                    .padding(.leading, headerHorizontalPadding)
                    .padding(.bottom, duoTitleBottomPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: topInset, alignment: .bottom)
            } else {
                Color.clear.frame(height: topInset).accessibilityHidden(true)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    compactTitleSlot(scrollProxy: scrollProxy, isVisible: !raisesTitle)
                    Spacer(minLength: 0)
                    eventListTabs(compactInline: true)
                }
                .padding(.horizontal, headerHorizontalPadding)

                VStack(alignment: .leading, spacing: 0) {
                    if !raisesTitle {
                        appTitle(scrollProxy: scrollProxy, wraps: true)
                            .accessibilitySortPriority(2)
                    }
                    eventListTabs(compactInline: true)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(.horizontal, headerHorizontalPadding)
            }
            .padding(.top, 4)
        }
        .foregroundStyle(.white)
        .overlay {
            appTitleLabel()
                .fixedSize()
                .hidden()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
                .onGeometryChange(for: CGSize.self, of: \.size) { duoTitleSize = $0 }
        }
    }

    @ViewBuilder
    private func compactTitleSlot(scrollProxy: ScrollViewProxy, isVisible: Bool) -> some View {
        // Keep the title's space in the tab row so the tabs stay in place when it moves up.
        if isVisible {
            appTitle(scrollProxy: scrollProxy)
                .accessibilitySortPriority(2)
        } else {
            appTitleLabel()
                .hidden()
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    private var selectionCount: some View {
        Text("\(viewModel.selectedEventIDs.count) selected")
            .font(.subheadline.weight(.medium))
            .foregroundColor(.white.opacity(0.9))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func eventListTabs(compactInline: Bool = false) -> some View {
        HStack(spacing: compactInline ? 8 : 0) {
            ForEach(EventListFilter.allCases, id: \.self) { filter in
                eventListTab(filter, compactInline: compactInline)
            }
        }
    }

    private func eventListTab(_ filter: EventListFilter, compactInline: Bool) -> some View {
        let isSelected = viewModel.filter == filter

        return Button {
            viewModel.setFilter(filter)
        } label: {
            ZStack {
                if compactInline {
                    Text(filter.title)
                        .font(.title3.weight(.semibold))
                        .hidden()
                        .accessibilityHidden(true)
                }
                Text(filter.title)
                    .font(.title3.weight(isSelected ? .semibold : .medium))
            }
            .dynamicTypeSize(.small...)
            .foregroundStyle(.white)
            .fixedSize(horizontal: compactInline, vertical: true)
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .frame(minWidth: compactInline ? 44 : nil, maxWidth: compactInline ? nil : .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if isSelected {
                    Capsule()
                        .fill(.white)
                        .frame(width: 44, height: 3)
                        .padding(.bottom, 6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isSelectionMode)
        .accessibilityLabel(filter.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(viewModel.isSelectionMode ? "Tap Cancel to switch lists" : "")
    }

    private var duoSelectionCount: Int? {
        usesDuoHomeToolbar && viewModel.isSelectionMode ? viewModel.selectedEventIDs.count : nil
    }

    private var titleAccessibilityLabel: String {
        guard let count = duoSelectionCount else { return "Forward, scroll to top" }
        return count == 0 ? "Select Events, 0 selected, scroll to top" : "\(count) selected, scroll to top"
    }

    private func appTitle(scrollProxy: ScrollViewProxy, wraps: Bool = false, alignment: Alignment = .leading) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                scrollProxy.scrollTo(topAnchorID, anchor: .top)
            }
        } label: {
            appTitleLabel(wraps: wraps, alignment: alignment)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(titleAccessibilityLabel)
        .accessibilityHint("Scrolls to the beginning of the current list")
        .accessibilityIdentifier("Scroll to top")
        .accessibilityAddTraits(.isHeader)
    }

    private func appTitleLabel(wraps: Bool = false, alignment: Alignment = .leading) -> some View {
        ZStack(alignment: alignment) {
            if usesDuoHomeToolbar {
                // Measure the same slot for browsing, selecting and the raised title's clearance check.
                Group {
                    Text("Select Events")
                    Text("\(viewModel.events.count) Selected").monospacedDigit()
                }
                .hidden()
                .accessibilityHidden(true)
            }
            if let count = duoSelectionCount {
                if count == 0 {
                    Text("Select Events")
                } else {
                    Text("\(count) Selected").monospacedDigit()
                }
            } else {
                Text("Forward")
            }
        }
        .font(.title2.bold())
        .fixedSize(horizontal: !wraps, vertical: true)
        .padding(.horizontal, 4)
        .frame(minWidth: 44, minHeight: 44)
    }

    private var leadingHeaderAction: some View {
        ZStack {
            if viewModel.isSelectionMode {
                Button {
                    viewModel.exitSelectionMode()
                } label: {
                    headerTextLabel("Cancel")
                }
                .buttonStyle(.plain)
            } else if viewModel.events.isEmpty {
                headerTextLabel("Select")
                    .hidden()
            } else {
                Button {
                    viewModel.enterSelectionMode()
                } label: {
                    headerTextLabel("Select")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func headerTextLabel(_ title: String) -> some View {
        Text(title)
            .padding(.horizontal, 12)
            .frame(minWidth: 44, minHeight: 44)
            .background(.black.opacity(0.25), in: Capsule())
            .contentShape(Rectangle())
            .fixedSize(horizontal: true, vertical: false)
    }

    private var trailingHeaderActions: some View {
        HStack(spacing: 8) {
            if viewModel.isSelectionMode {
                Button {
                    viewModel.confirmDeleteSelected()
                } label: {
                    trashLabel
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Trash")
                .disabled(viewModel.selectedEventIDs.isEmpty)
            }
            addEventButton { addEventLabel }
        }
    }

    private var maximumLeadingAction: some View {
        ZStack {
            headerTextLabel("Select")
            headerTextLabel("Cancel")
        }
    }

    private var maximumTrailingActions: some View {
        HStack(spacing: 8) {
            trashLabel
            addEventLabel
        }
        .fixedSize()
    }

    private var trashLabel: some View {
        Image(systemName: "trash")
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }

    // MARK: - Home Actions
    private var duoToolbarWidth: CGFloat { duoActionSize + 2 * duoGlassPadding }
    private var duoToolbarHeight: CGFloat { 2 * duoActionSize + duoActionSpacing }

    private var duoHomeToolbar: some View {
        VStack(spacing: duoActionSpacing) {
            if viewModel.isSelectionMode {
                Button {
                    viewModel.exitSelectionMode()
                } label: {
                    duoActionSymbol("xmark")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Cancel")

                Button {
                    viewModel.confirmDeleteSelected()
                } label: {
                    duoActionSymbol("trash", color: Color(red: 1, green: 0.73, blue: 0.79))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Trash")
                .disabled(viewModel.selectedEventIDs.isEmpty)
                .opacity(viewModel.selectedEventIDs.isEmpty ? 0.45 : 1)
            } else {
                addEventButton { duoActionSymbol("plus") }
                Button {
                    viewModel.enterSelectionMode()
                } label: {
                    duoActionSymbol("checkmark.circle")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Select")
                .accessibilityIdentifier("duo-select-events")
                .disabled(viewModel.events.isEmpty)
                .opacity(viewModel.events.isEmpty ? 0.45 : 1)
            }
        }
        .overlay {
            if viewModel.isSelectionMode {
                Rectangle()
                    .fill(.white.opacity(0.28))
                    .frame(width: 28, height: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .background {
            Color.clear
                .frame(width: duoToolbarWidth)
                .glassEffect(.regular.tint(Color(white: 0.18).opacity(0.88)), in: .capsule)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    private func duoActionSymbol(_ symbol: String, color: Color = .white) -> some View {
        Image(systemName: symbol)
            .font(.system(size: min(duoSymbolSize, 32), weight: .semibold))
            .foregroundStyle(color)
            .frame(width: duoActionSize, height: duoActionSize)
            .contentShape(Rectangle())
    }

    private func addEventButton<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        Button {
            viewModel.showingCreateEvent = true
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add Event")
        .accessibilityIdentifier("persistent-add-event")
    }

    private var addEventLabel: some View {
        Label("Add", systemImage: "plus")
            .padding(.horizontal, 12)
            .frame(minWidth: 44, minHeight: 44)
            .background(.black.opacity(0.25), in: Capsule())
            .contentShape(Rectangle())
            .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Event List
    private func eventList(usesDuoToolbar: Bool, usesCompactRows: Bool) -> some View {
        Group {
            if viewModel.listReadFailed {
                VStack {
                    Text("Couldn’t load events")
                        .font(.headline)
                    Button("Retry") { viewModel.fetchEvents() }
                        .buttonStyle(.bordered)
                }
            } else if viewModel.events.isEmpty {
                if viewModel.filter == .past {
                    emptyPastState
                } else if usesDuoToolbar {
                    Text("No upcoming events yet")
                        .font(.headline)
                        .foregroundStyle(Color(red: 0.15, green: 0.15, blue: 0.2))
                        .multilineTextAlignment(.center)
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18))
                } else {
                    Button {
                        viewModel.showingCreateEvent = true
                    } label: {
                        Label("Add New Event", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color(red: 0.45, green: 0.40, blue: 0.95))
                    .background(.white, in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityIdentifier("inline-add-event")
                }
            } else {
                ForEach(viewModel.events) { event in
                    if viewModel.isSelectionMode {
                        EventRowView(
                            event: event,
                            usesCompactLayout: usesCompactRows,
                            onDelete: {},
                            selectionMode: true,
                            isSelected: viewModel.isSelected(event),
                            onToggleSelection: {
                                viewModel.toggleSelection(for: event)
                            }
                        )
                        .onTapGesture {
                            viewModel.toggleSelection(for: event)
                        }
                    } else {
                        NavigationLink(value: event) {
                            EventRowView(event: event, usesCompactLayout: usesCompactRows) {
                                viewModel.confirmDelete(event)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

// MARK: - Toast View
private struct ToastBannerView: View {
    let toast: ToastData
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.style.iconName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.white)
            
            Text(toast.message)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(toast.style.background.opacity(0.95))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: Color.black.opacity(0.15), radius: 10, y: 6)
        .frame(maxWidth: 540)
    }
}

// MARK: - Empty States
private extension HomeView {
    var emptyPastState: some View {
        VStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 46, weight: .semibold))
                .foregroundColor(Color(red: 0.45, green: 0.40, blue: 0.95).opacity(0.8))
            
            Text("No past events yet")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Color(red: 0.15, green: 0.15, blue: 0.2))
            
            Text("Finished events will show up here after their date has passed.")
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(Color(red: 0.45, green: 0.45, blue: 0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .padding(20)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 2)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(
                    Color(red: 0.65, green: 0.60, blue: 0.95).opacity(0.8),
                    lineWidth: 1.25
                )
        )
    }
}

// MARK: - Custom Shape for Rounded Corners
struct RoundedCornerShape: Shape {
    var corners: UIRectCorner
    var radius: CGFloat
    
    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

#Preview {
    let config = ModelConfiguration(isStoredInMemoryOnly: true)
    let container = try! ModelContainer(for: Event.self, configurations: config)
    
    // Add sample events
    let sampleEvents = [
        Event(title: "Concert Night", emoji: "🎸", date: Calendar.current.date(byAdding: .day, value: 11, to: Date())!),
        Event(title: "Birthday Party", emoji: "🎂", date: Calendar.current.date(byAdding: .day, value: 38, to: Date())!),
        Event(title: "New Year", emoji: "🎉", date: Calendar.current.date(byAdding: .day, value: 80, to: Date())!)
    ]
    
    for event in sampleEvents {
        container.mainContext.insert(event)
    }
    
    return HomeView(modelContext: container.mainContext)
        .modelContainer(container)
}

