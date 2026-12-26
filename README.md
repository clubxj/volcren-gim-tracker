# Group Ironmen Tracker for Volcren

A Volcren plugin that does what RuneLite's [Group Ironmen Tracker](https://github.com/christoabrown/group-ironmen-tracker) does: it uploads your character to [groupiron.men](https://groupiron.men), or to your own server, in the same format. Groupmates on RuneLite and on Volcren show up side by side.

## Install

1. Use a Volcren release from 2026.12.25 or newer, and add `groupiron.men` to the HTTP whitelist in the loader's settings.
2. Download `group_ironmen_tracker.zip` from the [latest release](https://github.com/clubxj/volcren-gim-tracker/releases/latest) and unzip it.
3. On the client's page in the loader, click **Open plugins folder** and drop the `group_ironmen_tracker` folder in there.
4. In the game, open the VOLCREN panel and press **Reload plugins**.
5. Open the tracker's panel, agree to its question, type your group's name and token, then **Save**. The token isn't shown again.

The loader has to stay open, because it makes the web requests.

## Update

Volcren doesn't update plugins you add yourself. Download the newest release, replace the `group_ironmen_tracker` folder with the new one and press **Reload plugins**. Your group and collection log are kept: they are saved outside the plugin's folder, unencrypted, in `plugin-data/group_ironmen_tracker/` beside the plugins folder.

## What it sends

At most once a second, and only what changed: inventory, equipment, bank, seed vault, rune pouch, quiver, potion storage, group storage, deposit box deposits, skills, hitpoints, prayer, run energy, world, position, quests, achievement diaries, collection log and the NPC you fight. Run energy goes out in hundredths of a percent (0 to 10000) with a maximum of 100 beside it. That looks wrong but is what the original sends and the site expects: it ignores the maximum and divides by 10000.

Seasonal, deadman, tournament, beta, arena and speedrunning worlds are left out.

## Where it differs from the original

- **Only group ironmen:** on any other type of account it does nothing and never contacts the site, so alts on other clients stay out of it. The original asks the site about every character. A group ironman who isn't in the group you entered is still asked about, about every 10 seconds, but nothing else is sent.
- **Collection log:** the original gets the whole log from one search. A plugin can't see that, so this one adds each page when you open it, plus the search results you have more than one of. To get your whole log on the site, open every page that has something you own once and stay on it for a second or two. It keeps what it saw and merges it with the site's log before the first upload, because the site replaces the whole log each time.
- **Position in an instance** is approximate: the right area, not always the right tile.
- **What you interact with** is only an NPC whose health the game shows at the top left, found by its name. That display has to be on in the game's settings.
- **A disguised name:** if VOLCREN's panel replaces your display name, the real one is sent in lower case with spaces, so a real name with `-` or `_` isn't recognised while disguised.

## How it stays current

[update.yml](.github/workflows/update.yml) runs every day:

| Source | What it takes |
|---|---|
| RuneLite's latest release | quests, worn item ids, world types |
| The original plugin | diary and skill order, excluded worlds |
| The tracker site | quest names; if its quests and RuneLite's differ, the old list stays |
| Volcren's latest release | the SDK and loader the plugin is tested with |

If everything passes and the plugin changed, it publishes a new version. If something breaks, or the original plugin's code changes, it opens an issue and publishes nothing. Changes to the original's behaviour are ported by hand; `tracker.ported` in `upstream.json` is the commit it was last compared with.

## Work on it

```
tools/fetch_client.sh                          # Volcren's latest source, in .client/
tools/sync.py                                  # regenerates plugin/data/ and upstream.json
mise exec -- tools/lint.sh --fix               # format and types
mise exec -- python3 tests/run.py              # tests with a fake game
tests/server.sh start                          # a tracker server for tests/run.py --server <address>; needs Docker
tests/loader.sh                                # loads it with Volcren's own loader; needs Rust
```

A push to `main` releases. `plugin/data/` is generated, so change `tools/sync.py` instead.
