import ScoutDesignSystem
import ScoutDomain
import SwiftUI

struct PendingProfilePhoto {
    let replacing: UUID?
    let emptyIndex: Int
    let preview: UIImage?
}

/// BFF order and copy, typed native draft bindings. Device work is dispatched by the host.
struct ProfileComponentFactory: View {
    let node: ProfileNode
    let model: ProfileModel
    let photos: [UUID: UIImage]
    var pending: PendingProfilePhoto? = nil
    @Binding var dayRanges: [AvailabilityRange]
    let action: (ProfileAction, UUID?, Int?) -> Void
    var omitNavigation = false
    var selectedDays: Binding<Set<Int>> = .constant([])
    private var style: ScoutComponentStyle { node.presentation.nativeStyle }
    var body: some View {
        switch node.content {
        case .screen:
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 20) {
                ForEach(node.children) { child in
                    if case .navigation = child.content, omitNavigation { EmptyView() }
                    else { render(child) }
                }
            }.frame(maxWidth: .infinity, alignment: style.frameAlignment)
                .padding(style.padding ?? EdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24))
                .background(style.background ?? .clear)
        case .portable(let component):
            PortableComponentFactory(component: component, style: style) { ForEach(node.children) { render($0) } }
        case .navigation(let label, let operation):
            HStack(spacing: style.spacing ?? 8) {
                ScoutLogo(size: .onboarding)
                Spacer()
                Button { action(operation, nil, nil) } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                    .accessibilityLabel(label)
            }.foregroundStyle(style.foreground ?? ScoutTheme.primary)
                .padding(style.padding ?? EdgeInsets()).background(style.background ?? .clear)
        case .completion(let title, let summary, let detail, let current):
            ScoutProfileCompletion(title: title, summary: summary, detail: detail, current: current, total: 3, style: style)
        case .section(let title, let detail, let operation):
            ScoutProfileSectionRow(title: title, detail: detail, style: style) { action(operation, nil, nil) }
        case .input(let binding, let label, let placeholder, let helper, let multiline):
            if multiline {
                ScoutProfileTextArea(label: label, placeholder: placeholder, helper: helper, text: textBinding(binding), style: style)
            } else {
                ScoutInputField(label: label, placeholder: placeholder, helper: helper, value: textBinding(binding), style: style, input: binding == "age" ? .integer : .name)
            }
        case .photos(let labels):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
                Text(labels.title).font(ScoutTheme.font(.headline))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8)], spacing: 8) {
                    ForEach(Array((model.draft?.photoIds ?? []).enumerated()), id: \.element) { index, id in
                        let uploading = pending?.replacing == id
                        let image = uploading ? pending?.preview : photos[id]
                        ScoutProfilePhotoTile(image: image.map(Image.init(uiImage:)), state: uploading ? .uploading : .saved,
                            label: index == 0 ? labels.main : labels.extra, accessibilityLabel: index == 0 ? labels.main : labels.extra) {
                                action(labels.replace.action, id, nil)
                            }.contextMenu {
                                Button(labels.replace.label) { action(labels.replace.action, id, nil) }
                                if index > 0 { Button(labels.makeMain.label) { action(labels.makeMain.action, id, nil) } }
                                Button(labels.remove.label, role: .destructive) { action(labels.remove.action, id, nil) }
                            }
                    }
                    ForEach(0..<max(0, 3 - (model.draft?.photoIds.count ?? 0)), id: \.self) { index in
                        let uploading = pending != nil && pending?.replacing == nil && index == pending?.emptyIndex
                        ScoutProfilePhotoTile(image: uploading ? pending?.preview.map(Image.init(uiImage:)) : nil,
                            state: uploading ? .uploading : .empty, label: uploading ? model.text(.saving) : labels.empty,
                            accessibilityLabel: uploading ? model.text(.saving) : labels.choose.label) { action(labels.choose.action, nil, index) }
                    }
                }.disabled(model.busy || pending != nil)
                Text(labels.helper).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
            }.padding(style.padding ?? EdgeInsets()).foregroundStyle(style.foreground ?? ScoutTheme.primary).profileSurface(style)
        case .choices(let binding, let title, let helper, let multiple, let options):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
                Text(title).font(ScoutTheme.font(.headline))
                if !helper.isEmpty { Text(helper).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary) }
                ForEach(options) { option in
                    let selected = selected(binding, option.id)
                    Button { choose(binding, option.id, multiple: multiple) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(option.label).font(ScoutTheme.font(.headline))
                                if !option.detail.isEmpty { Text(option.detail).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary) }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(selected ? ScoutTheme.mint : ScoutTheme.secondary).accessibilityHidden(true)
                        }.padding(16).frame(minHeight: 56)
                            .background(selected ? ScoutTheme.selected : ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? ScoutTheme.accentBorder : ScoutTheme.border))
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.foregroundStyle(style.foreground ?? ScoutTheme.primary).padding(style.padding ?? EdgeInsets()).profileSurface(style)
        case .location(let title, let helper, let radius, let unit, let use):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
                Text(title).font(ScoutTheme.font(.headline))
                Text(helper).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
                button(use)
                if let location = model.draft?.location {
                    let miles = location.radiusMiles
                    HStack { Text(radius); Spacer(); Text("\(miles) \(unit)") }
                    Slider(value: Binding(get: { Double(miles) }, set: { value in
                        model.edit(.location, deferSync: true) { $0.location?.radiusMiles = Int(value) }
                    }), in: 1...62, step: 1).accessibilityLabel(radius).accessibilityValue("\(miles) miles").tint(ScoutTheme.mint)
                }
            }.padding(style.padding ?? EdgeInsets()).foregroundStyle(style.foreground ?? ScoutTheme.primary).profileSurface(style)
        case .day(let day, let label, let empty, let add, let edit, let operation):
            let ranges = model.draft?.availability?.days.first(where: { $0.day == day })?.ranges ?? []
            ScoutAvailabilityDayRow(day: label, summary: ranges.isEmpty ? empty : ranges.map { "\(time($0.startMinute))–\(time($0.endMinute))" }.joined(separator: ", "), actionLabel: ranges.isEmpty ? add : edit, available: !ranges.isEmpty, style: style) { action(operation, nil, nil) }
        case .timeZone(let labels):
            Button { action(labels.action, nil, nil) } label: {
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                    Text(labels.label).font(ScoutTheme.font(.label))
                    Text(model.draft?.availability?.timeZone ?? TimeZone.current.identifier).font(ScoutTheme.font(.body))
                    Text(labels.helper).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }.buttonStyle(.plain).foregroundStyle(style.foreground ?? ScoutTheme.primary).padding(style.padding ?? EdgeInsets()).profileSurface(style)
            WeeklyAvailabilitySummary(days: model.draft?.availability?.days ?? AvailabilitySchedule(timeZone: "UTC").days)
        case .rangeBar(let day, let segments, let labels, let accessibility):
            let ranges = day == nil ? segments.map { ScoutAvailabilityRangeBar.Segment(id: $0.id, startMinute: $0.startMinute, endMinute: $0.endMinute) } : dayRanges.enumerated().map { ScoutAvailabilityRangeBar.Segment(id: String($0.offset), startMinute: $0.element.startMinute, endMinute: $0.element.endsNextDay ? 1440 : $0.element.endMinute) }
            ScoutAvailabilityRangeBar(segments: ranges, scaleLabels: labels, accessibilityLabel: accessibility, style: style)
        case .rangeEditor(let editor):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
                if dayRanges.isEmpty { Text(editor.empty).foregroundStyle(ScoutTheme.secondary) }
                ForEach(dayRanges.indices, id: \.self) { index in
                    VStack(spacing: 8) {
                        HStack {
                            minutePicker(editor.from, index: index, start: true)
                            minutePicker(editor.to, index: index, start: false)
                        }
                        Toggle(editor.nextDay, isOn: Binding(get: { dayRanges.indices.contains(index) && dayRanges[index].endsNextDay }, set: { if dayRanges.indices.contains(index) { dayRanges[index].endsNextDay = $0 } })).tint(ScoutTheme.mint)
                        Button(editor.remove.label, role: .destructive) { action(editor.remove.action, nil, index) }.frame(minHeight: 44)
                    }
                }
                button(editor.add).disabled(AvailabilitySchedule.nextFreeRange(in: dayRanges) == nil)
                ScheduleTargets(selection: selectedDays, source: editor.day)
                if let issue = scheduleIssue(source: editor.day) {
                    Label(issue, systemImage: "exclamationmark.circle").font(ScoutTheme.font(.body))
                        .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            }.padding(style.padding ?? EdgeInsets()).foregroundStyle(style.foreground ?? ScoutTheme.primary).profileSurface(style)
        case .actions(let buttons):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) { ForEach(Array(buttons.enumerated()), id: \.offset) { button($0.element) } }
                .padding(style.padding ?? EdgeInsets()).background(style.background ?? .clear)
        }
    }
    private func render(_ child: ProfileNode) -> AnyView { AnyView(Self(node: child, model: model, photos: photos, pending: pending, dayRanges: $dayRanges, action: action, selectedDays: selectedDays)) }
    private func scheduleIssue(source: Int) -> String? {
        do {
            let schedule = model.draft?.availability ?? AvailabilitySchedule(timeZone: TimeZone.current.identifier)
            _ = try schedule.applying(dayRanges, from: source, to: selectedDays.wrappedValue)
            return nil
        } catch AvailabilityValidation.overlap { return "These times overlap. Adjust a range or check the next day." }
        catch AvailabilityValidation.invalidDays { return "Choose at least one day." }
        catch AvailabilityValidation.tooManyRanges { return model.text(.tooManyRanges) }
        catch { return model.text(.invalidRange) }
    }
    private func blocked(_ operation: ProfileAction) -> Bool {
        switch operation {
        case .saveSection: return pending != nil
        case .applyDay(let day): return scheduleIssue(source: day) != nil
        case .publish: return model.busy
        default: return false
        }
    }
    @ViewBuilder private func button(_ button: ProfileButton) -> some View {
        switch button.style {
        case .primary:
            Button { action(button.action, nil, nil) } label: {
                if button.action == .publish && model.phase == .publishing {
                    ProgressView().tint(ScoutTheme.inverse)
                        .accessibilityLabel(model.text(.saving))
                        .accessibilityIdentifier("profile.publishing")
                } else {
                    Text(button.label)
                }
            }
            .buttonStyle(ScoutPrimaryButtonStyle(style: button.presentation.nativeStyle))
            .disabled(blocked(button.action))
        case .secondary, .text:
            Button(button.label) { action(button.action, nil, nil) }.buttonStyle(ScoutTextButtonStyle(style: button.presentation.nativeStyle)).frame(maxWidth: .infinity).disabled(blocked(button.action))
        }
    }
    private func textBinding(_ field: String) -> Binding<String> {
        Binding(get: {
            switch field { case "firstName": model.draft?.firstName ?? ""; case "age": model.draft?.age.map(String.init) ?? ""; default: model.draft?.bio ?? "" }
        }, set: { value in
            model.edit(field == "bio" ? .photosBio : .basics, deferSync: true) {
                switch field { case "firstName": $0.firstName = value; case "age": $0.age = Int(value); default: $0.bio = value }
            }
        })
    }
    private func selected(_ binding: String, _ id: String) -> Bool {
        switch binding {
        case "skill": model.draft?.skill?.rawValue == id
        case "intensity": model.draft?.intensity?.rawValue == id
        case "intents": model.draft?.intents.contains(where: { $0.rawValue == id }) == true
        default: model.draft?.sportId == id
        }
    }
    private func choose(_ binding: String, _ id: String, multiple: Bool) {
        model.edit(binding == "sportId" ? .basics : .game, deferSync: true) {
            switch binding {
            case "skill": $0.skill = ProfileSkill(rawValue: id)
            case "intensity": $0.intensity = ProfileIntensity(rawValue: id)
            case "intents": if let value = ProfileIntent(rawValue: id) { if $0.intents.contains(value) { $0.intents.removeAll { $0 == value } } else { $0.intents.append(value) } }
            default: $0.sportId = id
            }
        }
    }
    private func time(_ minute: Int) -> String {
        if minute == 1440 { return "24:00" }
        var components = DateComponents(); components.year = 2001; components.month = 1; components.day = 1; components.hour = minute / 60; components.minute = minute % 60
        let calendar = Calendar(identifier: .gregorian)
        return (calendar.date(from: components) ?? .distantPast).formatted(date: .omitted, time: .shortened)
    }
    private func minutePicker(_ label: String, index: Int, start: Bool) -> some View {
        let selected = dayRanges.indices.contains(index) ? (start ? dayRanges[index].startMinute : dayRanges[index].endMinute) : 0
        return VStack(alignment: .leading, spacing: 8) {
            Text(label).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
            Menu {
                ForEach(Array(stride(from: 0, through: start ? 1425 : 1440, by: 15)), id: \.self) { minute in
                    Button {
                        guard dayRanges.indices.contains(index) else { return }
                        if start { dayRanges[index].startMinute = minute } else { dayRanges[index].endMinute = minute }
                    } label: {
                        if selected == minute { Label(time(minute), systemImage: "checkmark") }
                        else { Text(time(minute)) }
                    }.disabled(dayRanges.indices.contains { other in
                        guard other != index, dayRanges.indices.contains(index) else { return false }
                        let range = dayRanges[other]
                        let end = range.endsNextDay ? 1440 : range.endMinute
                        if start { return minute >= range.startMinute && minute < end }
                        return !dayRanges[index].endsNextDay && minute > range.startMinute && minute <= end
                    })
                }
            } label: {
                Text(time(selected)).font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.primary)
                    .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .background(ScoutTheme.canvas, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(ScoutTheme.border))
            }.accessibilityLabel(label).accessibilityValue(time(selected))
        }
    }
}

private extension View {
    func profileSurface(_ style: ScoutComponentStyle) -> some View {
        self.multilineTextAlignment(style.textAlignment)
            .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .background(style.background ?? .clear, in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).stroke(style.border ?? .clear))
    }
}
