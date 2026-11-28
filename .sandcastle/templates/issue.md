<!-- toddler issue template (GitHub), shaped like the to-tickets issue template. Delete this comment.
Use the `toddler` label where to-tickets says ready-for-agent: only `toddler` issues are picked up. Add `parallel-safe` if it can run beside other issues. `blocked` or `on-hold` holds it back. Add `adult` when a person, not toddler, should do it: toddler never picks it.
Publish blockers first, then for each issue:
  n=$(gh issue create --repo <owner/repo> --title "<Issue title>" --label toddler --body-file <this file> | grep -o '[0-9]*$')
  gh api -X POST repos/<owner/repo>/issues/<spec n>/sub_issues -F sub_issue_id=$(gh api repos/<owner/repo>/issues/$n --jq .id)
  gh api -X POST repos/<owner/repo>/issues/$n/dependencies/blocked_by -F issue_id=$(gh api repos/<owner/repo>/issues/<blocker n> --jq .id)
Blockers are native edges, so there is no "Blocked by" section. -->
## Parent

#<spec n>

## What to build

<The end-to-end behaviour this issue makes work, from the user's perspective: one thin vertical slice, demoable on its own, sized for one fresh agent session. Not a layer-by-layer list; no file paths or code snippets.>

## Acceptance criteria

- [ ] <Criterion the reviewer can verify>
- [ ] <Criterion>
