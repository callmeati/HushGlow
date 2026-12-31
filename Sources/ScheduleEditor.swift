import Cocoa

final class ScheduleEditor: NSView {
    unowned let owner: AppDelegate
    let start = NSDatePicker()
    let end = NSDatePicker()
    let apply = NSButton(title: L10n.tr("schedule.apply"), target: nil, action: nil)
    private let hint = NSTextField(labelWithString: "")

    init(owner: AppDelegate, width: CGFloat = 244) {
        self.owner = owner
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 148))
        let pickerWidth: CGFloat = 118
        let pickerX = width - 9 - pickerWidth
        let labelWidth = max(65, pickerX - 16)
        for (picker, title, minutes, y) in [(start, L10n.tr("schedule.on"), owner.prefs.onMinutes, CGFloat(113)),
                                            (end, L10n.tr("schedule.off"), owner.prefs.offMinutes, CGFloat(76))] {
            let label = NSTextField(labelWithString: title)
            label.frame = NSRect(x: 10, y: y + 3, width: labelWidth, height: 20)
            addSubview(label)
            picker.frame = NSRect(x: pickerX, y: y, width: pickerWidth, height: 27)
            picker.datePickerStyle = .textFieldAndStepper
            picker.datePickerElements = .hourMinute
            picker.isContinuous = true
            picker.locale = Locale(identifier: "en_GB")
            // Time-of-day only. A fixed offset keeps DST changes out of the editor.
            picker.timeZone = TimeZone(secondsFromGMT: 0)
            picker.dateValue = Date(timeIntervalSinceReferenceDate: Double(minutes * 60))
            picker.setAccessibilityLabel(title)
            picker.target = self
            picker.action = #selector(validate)
            addSubview(picker)
        }
        hint.font = .systemFont(ofSize: 12)
        hint.lineBreakMode = .byTruncatingTail
        hint.frame = NSRect(x: 10, y: 45, width: width - 20, height: 20)
        addSubview(hint)
        let buttonWidth = floor((width - 16) / 2)
        let cancel = NSButton(title: L10n.tr("schedule.cancel"), target: self, action: #selector(cancelEdit))
        cancel.frame = NSRect(x: 6, y: 5, width: buttonWidth, height: 32)
        addSubview(cancel)
        apply.target = self
        apply.action = #selector(save)
        apply.frame = NSRect(x: width - 6 - buttonWidth, y: 5, width: buttonWidth, height: 32)
        apply.keyEquivalent = "\r"
        addSubview(apply)
        validate()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func minutes(_ picker: NSDatePicker) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.component(.hour, from: picker.dateValue) * 60 + calendar.component(.minute, from: picker.dateValue)
    }

    @objc func validate() {
        let on = minutes(start), off = minutes(end)
        apply.isEnabled = on != off && !owner.isWorking
        hint.textColor = on == off ? .systemRed : .secondaryLabelColor
        if on == off {
            hint.stringValue = L10n.tr("schedule.same_time")
        } else if on > off {
            hint.stringValue = L10n.fmt("schedule.daily_overnight_format", Preferences.formatTime(on), Preferences.formatTime(off))
        } else {
            hint.stringValue = L10n.fmt("schedule.daily_format", Preferences.formatTime(on), Preferences.formatTime(off))
        }
    }

    @objc func save() {
        window?.makeFirstResponder(nil)
        validate()
        guard apply.isEnabled else { return }
        owner.prefs.onMinutes = minutes(start)
        owner.prefs.offMinutes = minutes(end)
        cancelEdit()
        owner.restartMode(.schedule)
    }

    @objc func cancelEdit() { owner.menu.navigate(.settings) }
}
