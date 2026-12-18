# Contributor and AI guidance

- Use `.github/pull_request_template.md` for every PR. Keep explanations blunt
  and short; include concrete validation and material risks.
- Before reviewing a PR, read and follow [.github/AI_REVIEW.md](.github/AI_REVIEW.md)
  for review scope, comment formats, and exact label transitions.
- Jira is optional and disabled unless the user enables it. Do not invent ticket keys.
  When enabled, mention only the ticket implemented by the PR.
- Do not review your own PR. Leave formal approval and merging to a human.

## Reviewable PR scope

- One reviewable behavior change per PR. Once ready for review, stop adding new feature
  work; put later milestones in separate dependent PRs when necessary.
- Aim for roughly 10–20 hand-edited files and a few hundred meaningful changed lines.
  This is a review target, not a hard limit. Split larger work when practical, or explain
  the dependency that requires it to stay together.
- Report canonical mirrored fixtures and generated/supplied assets separately from
  implementation size. Never minify mirrors or regenerate fingerprints to shrink a diff.
- Descriptions distinguish implementation, contract assets and validation, and explicitly
  state the base/dependency PRs and merge order. Keep each intermediate PR buildable,
  with the tests and contract assets required by its behavior.
- Before rewriting a stack, inspect actual base/head branches and dependent PRs, preserve
  a complete backup branch, then verify GitHub file lists after rebasing/retargeting.
  Preserve existing PR threads where practical and explain superseded scope.

## Contract fixture scope

Every new committed fixture must document a distinct compatibility or exact-serialization
behavior. Account types, entitlements and onboarding combinations belong primarily in backend
Java composer tests. Use explicit parameterized native mutations for repetitive invalid cases;
validate the shared baseline and assert the intended failure category where practical. Retain
independently authored shared examples for cross-platform boundaries and native UI previews.
There is no arbitrary fixture-count target. Confirm actual consumers before retiring a contract
version, and keep any retirement separately reviewable from fixture cleanup.

## Stacked pull requests

- Start independent work from fresh `origin/develop` and target `develop`.
- When work needs an unmerged PR in this repo, branch from its latest head and target that branch. Keep each layer focused and buildable.
- Open dependent layers as **drafts**. Start each description with **⛔ Waiting for #N** and list the actual base, parent link and merge order. Only the first unblocked layer targeting `develop` may be ready for merge.
- After each merge, the author must fetch and check GitHub's actual base and head for the next layer. Retarget to `develop` if necessary. If commits reappear after a squash or rebase, back up affected branches and replay only the outstanding changes. Preserve PR threads and check downstream bases.
- Verify commits, changed files, tests and CI against the new base. Update the description and request fresh review before recommending a merge. If the parent closes unmerged or the base is unclear, keep the child draft and flag it.
- Cross-repo dependencies use separate PRs against each repo's `develop`. Link them and state merge and deployment order. Keep blocked work draft.

## Rendering and component reuse

- The BFF chooses content, copy, component order, permitted actions and supported presentation. Keep business decisions on the server. Use existing typed contracts and validate at the boundary.
- On iOS, factories route typed components to native views and forward actions. Put layout in dedicated views. Compose reusable atoms, molecules and organisms from the design system. Reuse a shared card header even when the card bodies differ.
- View models own presentation state and user events. Repositories handle data access. Keep networking and session ownership out of rendering. Keep native gestures, accessibility and platform behavior local.
- Start with messaging as affected components change. Preserve current behavior and test the touched flow. No wholesale rewrite, mandatory extra factory layers or new schemas for local view extraction.
