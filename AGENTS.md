## Agent skills

### Issue tracker

Issues and specs live in GitHub Issues on `Ch2new/Chick-Anime-Roblox-Script`, managed with `gh`. External PRs are not a triage surface. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default labels: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.

## Game design documents

Design documents live in a separate repo, `Chick-Anime-Roblox` (https://github.com/Ch2new/Chick-Anime-Roblox), cloned as a sibling of this repo. Read it whenever you need the game's design: gameplay, world, economy, scope, decisions, or terms. Pages are in `content/`, terms in `GLOSSARY.md`.

Pull before every read. In Bash:

```bash
DOCS="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")/../Chick-Anime-Roblox"
git -C "$DOCS" fetch --prune
git -C "$DOCS" remote set-head origin --auto
git -C "$DOCS" status -sb
```

- On the default branch (`origin/HEAD`), clean and behind: `git -C "$DOCS" pull --ff-only`, then read the files.
- On another branch, dirty, or diverged: leave the checkout as it is and read the latest with `git -C "$DOCS" show origin/HEAD:<path>`.
- Folder missing: `git clone https://github.com/Ch2new/Chick-Anime-Roblox.git "$DOCS"`.
- Fetch failed: tell the user the documents may be out of date.

Refer to repo files by paths relative to the repo root, since each programmer's machine differs.
