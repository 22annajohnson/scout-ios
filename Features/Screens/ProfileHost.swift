import PhotosUI
import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct ProfileHost: View {
    let userID: UUID
    let model: ProfileModel
    let location: any OnboardingLocationProviding
    let photoProcessor: any OnboardingPhotoPreparing
    let close: () -> Void
    let published: () -> Void
    @State private var confirmExit = false
    @State private var confirmDiscard = false
    @State private var day: Int?
    @State private var selectedDays = Set<Int>()
    @State private var ranges: [AvailabilityRange] = []
    @State private var photos: [UUID: UIImage] = [:]
    @State private var picker = false
    @State private var selection: PhotosPickerItem?
    @State private var replacing: UUID?
    @State private var processing = false
    @State private var preview: UIImage?
    @State private var deviceTask: Task<Void, Never>?
    @State private var zoneLabels: ProfileTimeZoneLabels?
    @State private var zone = TimeZone.current.identifier
    @State private var zoneSearch = ""
    private var current: ProfileNode? { day.flatMap { model.snapshot?.days[$0] } ?? model.snapshot?.screens[model.section] }
    var body: some View {
        VStack(spacing: 0) {
            if let header = current?.children.first(where: { if case .navigation = $0.content { return true }; return false }) {
                ProfileComponentFactory(node: header, model: model, photos: photos, pending: processing ? PendingProfilePhoto(replacing: replacing, preview: preview) : nil, dayRanges: $ranges, action: dispatch)
                    .padding(.horizontal, 24).padding(.top, 8)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        if let current {
                            ProfileComponentFactory(node: current, model: model, photos: photos, pending: processing ? PendingProfilePhoto(replacing: replacing, preview: preview) : nil, dayRanges: $ranges, action: dispatch, omitNavigation: true, selectedDays: $selectedDays)
                        } else { ScoutLoadingScreen(model.text(.loading)) }
                        if let message = model.message {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(message).font(ScoutTheme.font(.headline))
                                ForEach(model.fieldErrors.sorted(by: { $0.key < $1.key }), id: \.key) { Text($0.value) }
                                if model.fieldErrors.isEmpty {
                                    Button(model.text(.retry)) { Task { await model.save() } }.disabled(model.busy || processing)
                                    Button(model.text(.discard), role: .destructive) { confirmDiscard = true }.disabled(model.busy || processing)
                                } else {
                                    Button(model.text(.keepEditing)) { model.dismissMessage() }
                                }
                            }.font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.primary)
                                .fixedSize(horizontal: false, vertical: true).padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                                .padding(.horizontal, 24).padding(.bottom, 32).id("profile.error")
                        }
                    }
                }.id(day.map(String.init) ?? model.section.rawValue)
                    .onChange(of: model.message) { _, message in
                        if message != nil { proxy.scrollTo("profile.error", anchor: .bottom) }
                    }
            }
        }.scrollDismissesKeyboard(.interactively).background(ScoutAtmosphere())
            .overlay(alignment: .bottom) {
                if processing && model.section != .photosBio {
                    ScoutLoadingIndicator(model.text(.saving)).padding(12).background(ScoutTheme.canvas, in: Capsule()).allowsHitTesting(false)
                }
            }
            .alert("Unsaved changes", isPresented: $confirmExit) {
                if let day {
                    Button("Save times") { dispatch(.applyDay(day), nil, nil) }
                    Button("Discard changes", role: .destructive) { leaveEditor() }
                } else {
                    Button("Save draft") {
                        leaveEditor()
                        Task { await model.save() }
                    }
                    if model.section != .overview && model.local?.pending == nil {
                        Button("Discard changes", role: .destructive) {
                            if model.discardSection() { leaveEditor() }
                        }
                    }
                }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text(day == nil ? "Save your changes to your private draft before leaving?" : "Save these times for the selected days before leaving?")
            }
            .confirmationDialog(model.text(.discardTitle), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(model.text(.discard), role: .destructive) { Task { await model.discardLocalChanges() } }
                Button(model.text(.keepEditing), role: .cancel) { }
            } message: { Text(model.text(.discardDetail)) }
            .photosPicker(isPresented: $picker, selection: $selection, matching: .images, preferredItemEncoding: .current)
            .task(id: selection) {
                guard let selection else { return }
                processing = true
                defer { processing = false; preview = nil; self.selection = nil }
                do {
                    guard let raw = try await selection.loadTransferable(type: Data.self) else { throw OnboardingDeviceFailure.invalidPhoto }
                    let jpeg = try await photoProcessor.prepare(raw)
                    try Task.checkCancellation()
                    preview = await UIImage(data: jpeg)?.byPreparingThumbnail(ofSize: CGSize(width: 256, height: 256))
                    try Task.checkCancellation()
                    await model.upload(jpeg, replacing: replacing)
                } catch is CancellationError { return } catch { model.deviceFailure(error) }
            }
            .task(id: model.draft?.photoIds) {
                let ids = model.draft?.photoIds ?? []
                photos = photos.filter { ids.contains($0.key) }
                for id in ids where photos[id] == nil {
                    do {
                        let data = try await model.photo(id)
                        try Task.checkCancellation()
                        guard let image = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: 256, height: 256))
                        else { throw OnboardingDeviceFailure.invalidPhoto }
                        try Task.checkCancellation()
                        photos[id] = image
                    } catch is CancellationError { return } catch { model.deviceFailure(error) }
                }
            }
            .sheet(isPresented: Binding(get: { zoneLabels != nil }, set: { if !$0 { zoneLabels = nil } })) {
                if let labels = zoneLabels {
                    NavigationStack {
                        List {
                            ForEach(TimeZone.knownTimeZoneIdentifiers.filter { zoneSearch.isEmpty || $0.localizedCaseInsensitiveContains(zoneSearch) }, id: \.self) { identifier in
                                Button { zone = identifier } label: {
                                    HStack { Text(identifier); Spacer(); if zone == identifier { Image(systemName: "checkmark").accessibilityHidden(true) } }
                                }.accessibilityAddTraits(zone == identifier ? .isSelected : [])
                            }
                        }.searchable(text: $zoneSearch, prompt: labels.search)
                            .navigationTitle(labels.label)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) { Button(labels.cancel) { zoneLabels = nil } }
                                ToolbarItem(placement: .confirmationAction) { Button(labels.confirm) {
                                    model.edit(.availability) {
                                        var schedule = $0.availability ?? .init(timeZone: zone)
                                        schedule.timeZone = zone; $0.availability = schedule
                                    }
                                    zoneLabels = nil
                                } }
                            }
                    }
                }
            }
            .onDisappear { deviceTask?.cancel(); deviceTask = nil; photos = [:] }
    }
    private func leaveEditor() {
        if day != nil { day = nil; ranges = [] }
        else if model.section != .overview { model.select(.overview) }
        else { close() }
    }

    private func dispatch(_ action: ProfileAction, _ photoID: UUID?, _ index: Int?) {
        switch action {
        case .close, .back:
            if let day {
                let original = model.draft?.availability?.days.first { $0.day == day }?.ranges ?? []
                if original != ranges || selectedDays != [day] { confirmExit = true; return }
            } else if model.hasUnsavedChanges { confirmExit = true; return }
            leaveEditor()
        case .editSection(let section): day = nil; model.select(section)
        case .saveSection:
            model.select(.overview)
            Task { await model.save() }
        case .publish:
            guard !model.busy, !processing else { return }
            let disclosed = model.section == .overview && current?.containsAvailabilityDisclosure == true
            Task {
                guard !model.busy else { return }
                await model.publish(disclosedAvailability: disclosed)
                if model.canSwipe && model.message == nil { published() }
            }
        case .useLocation:
            guard deviceTask == nil, !processing else { return }
            deviceTask = Task {
                defer { deviceTask = nil }
                do {
                    let area = try await location.requestArea(); try Task.checkCancellation()
                    model.edit(.location, deferSync: true) { $0.location = .init(latitude: area.latitude, longitude: area.longitude, radiusMiles: $0.location?.radiusMiles ?? 16) }
                } catch { model.deviceFailure(error) }
            }
        case .choosePhoto, .replacePhoto:
            guard !model.busy, !processing else { return }
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            replacing = photoID; picker = true
        case .removePhoto:
            guard !model.busy, !processing, let photoID else { return }
            model.edit(.photosBio, deferSync: true) { $0.photoIds.removeAll { $0 == photoID } }
        case .makeMain:
            guard !model.busy, !processing, let photoID else { return }
            model.edit(.photosBio, deferSync: true) { $0.photoIds.removeAll { $0 == photoID }; $0.photoIds.insert(photoID, at: 0) }
        case .chooseTimeZone:
            guard let current else { return }
            zoneLabels = findZone(current); zone = model.draft?.availability?.timeZone ?? TimeZone.current.identifier; zoneSearch = ""
        case .editDay(let value):
            day = value; selectedDays = [value]; ranges = model.draft?.availability?.days.first(where: { $0.day == value })?.ranges ?? []
        case .addRange(let value):
            guard day == value, ranges.count < 8 else { return }
            if let free = AvailabilitySchedule.nextFreeRange(in: ranges) { ranges.append(free) }
        case .removeRange(let value):
            guard day == value, let index, ranges.indices.contains(index) else { return }; ranges.remove(at: index)
        case .applyDay(let value):
            guard day == value else { return }
            do {
                var schedule = model.draft?.availability ?? .init(timeZone: TimeZone.current.identifier)
                schedule = try schedule.applying(ranges, from: value, to: selectedDays)
                model.edit(.availability) { $0.availability = schedule }
                day = nil; ranges = []
            } catch { model.deviceFailure(error) }
        }
    }
    private func findZone(_ node: ProfileNode) -> ProfileTimeZoneLabels? {
        if case .timeZone(let labels) = node.content { return labels }
        return node.children.compactMap(findZone).first
    }
}
