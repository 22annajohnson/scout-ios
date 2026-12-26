import ScoutDomain
import SwiftUI

struct InboxAvatar: View {
    let model: MatchInboxModel
    let event: MatchEvent
    let name: String

    var body: some View {
        MatchAvatar(data: model.image(event), name: name)
            .task(id: [event.id, event.photoID]) { await load() }
    }

    func load() async {
        await model.photo(event)
    }
}
