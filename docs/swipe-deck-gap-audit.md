# Scout V2 swipe deck · December 14

Compared the [card and prototype](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/?node-id=40-1632), [availability variants](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/?node-id=35-55), [signal notes](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/?node-id=525-9359) and [match handoff](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/?node-id=448-8977) with the merged mobile and backend code.

| Priority | Change | Dependency |
| --- | --- | --- |
| Now | Replace the overlap text with a Monday–Sunday selector, shared count, suggested window, local axis and accessible summaries. Reserve gestures in the panel for browsing days. | Existing seven-day intersection, saved schedules and time zones. Opt-in weekly response on candidate reads. No ranking change. Show published player hours independently of shared intervals with week-v2. |
| Next | Add Similar level, Challenge me and Flexible per sport, then use those preferences for the match-vibe headline. | Profile editor, published preference, evidence-based presets and rules for missing data. Existing play intensity is a different choice. |
| Next | Show the selected sport and real format, games played and attendance in On the court. Populate the three highlights when supported. | Format preference plus completed games and verified attendance. Additional sports require onboarding and eligibility support. Keep unsupported stats unavailable. |
| Later | Show player descriptors, review count and evidence behind traits. | Post-game reviews, minimum sample and privacy policy. Keep individual feedback private. |
| Later | Replace the unavailable score with Scout level, progress and the level detail overlay. | Approved participation points, thresholds, ledger and level breakdown. Sample level 8 is illustrative. |
| Later | Show mutual friends under identity and open the friends overlay. | Confirmed friendships, visibility, consent and blocks. Server must filter the count and names together. Hide when empty. |
| Later | Open the matched conversation from the celebration and inbox. | Participant-only threads, message history, sending and block/unmatch enforcement. Current Messages opens a match row. |
| Product decision | Resurface a previous pass after an incoming like when the deck is thin. | Eligibility rules for cooldown, deck size, fresh decisions, blocked/reported/unmatched exclusions and private prior actions. Current V1 excludes all previously actioned players. |
| Product decision | Enable lightning/invite. | Define behavior, booking or invitation flow and permissions. Leave disabled until agreed. |

Preserve tap-to-browse photos, card-only pass/like decisions, floating icon tabs, empty-deck radius consent and earlier-liker banner/inbox behavior. These agreed interactions supersede older prototype notes. Availability-based sorting or excluding zero-overlap players would be a separate ranking or eligibility decision.
