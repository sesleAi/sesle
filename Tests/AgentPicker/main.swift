import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let integrations = AgentIntegrations()
let installed = integrations.installedAgents()
for agents in [[CodingAgent.pi], CodingAgent.allCases, installed] where !agents.isEmpty {
    let dialog = NSAlert()
    dialog.messageText = "Set Up Agent Hooks"
    dialog.informativeText = "Choose which agents share submitted prompts with Tiny Dictate for local correction checks. Tiny Dictate saves only vocabulary."
    let view = AgentPicker(agents: agents, integrations: integrations)
    dialog.accessoryView = view
    dialog.addButton(withTitle: "Save")
    dialog.addButton(withTitle: "Cancel")
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
        precondition(view.buttons.map(\.title) == agents.map(\.name))
        var last = view.bounds.maxY
        for (agent, button) in zip(agents, view.buttons) {
            precondition(button.window === dialog.window && !button.isHiddenOrHasHiddenAncestor)
            precondition(view.bounds.contains(button.frame) && button.frame.maxY <= last)
            precondition(button.frame.width > 0 && button.frame.height > 0)
            last = button.frame.minY
            let center = NSPoint(x: button.frame.midX, y: button.frame.midY)
            precondition(view.hitTest(view.convert(center, to: view.superview)) === button)
            let original = button.state
            precondition((original == .on) == integrations.configured(agent))
            button.performClick(nil)
            precondition(button.state != original)
            button.performClick(nil)
            precondition(button.state == original)
        }
        let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try! bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "build/agent-picker/rows.png"))
        NSApp.abortModal()
    }
    precondition(dialog.runModal() == .abort)
    print("Visible and clickable:", agents.map(\.name))
}
