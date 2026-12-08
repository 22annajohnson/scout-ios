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
