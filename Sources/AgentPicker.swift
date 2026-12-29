import AppKit

/// NSAlert sizes its accessory by frame. Give each checkbox its final frame
/// before presentation, including when invoked inside the setup window.
final class AgentPicker: NSView {
    let buttons: [NSButton]

    init(agents: [CodingAgent], integrations: AgentIntegrations) {
        buttons = agents.map { agent in
            let button = NSButton(checkboxWithTitle: agent.name, target: nil, action: nil)
            button.state = integrations.configured(agent) ? .on : .off
            button.toolTip = integrations.location(agent).path
            button.sizeToFit()
            return button
        }
        let rowHeight = max(26, (buttons.map { $0.frame.height }.max() ?? 0) + 8)
        let width = max(250, (buttons.map { $0.frame.width }.max() ?? 0) + 8)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: rowHeight * CGFloat(buttons.count)))
        for (index, button) in buttons.enumerated() {
            let top = bounds.height - CGFloat(index) * rowHeight
            button.setFrameOrigin(NSPoint(x: 2, y: floor(top - (rowHeight + button.frame.height) / 2)))
            addSubview(button)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }
}
