# Screenshot set

`make_screenshots.sh` builds a Debug copy of Merger for the Mac and captures six states, light and dark, at
2x. Each one is saved twice: the window alone with its shadow on a transparent background, and the window
on a gradient.

| State | File | Shows |
| --- | --- | --- |
| `list` | `01-list.png` | Your merge requests, with pipelines in every state |
| `reviews` | `02-reviews.png` | Requests that wait for your review |
| `repository` | `03-repository.png` | The list for one repository |
| `accounts` | `04-accounts.png` | A GitLab and a GitHub account |
| `settings` | `05-settings.png` | The general settings |
| `empty` | `06-empty.png` | Nothing left to do |

## Quick start

```bash
Scripts/screenshots/make_screenshots.sh

# One state while iterating
Scripts/screenshots/make_screenshots.sh --state reviews --skip-frames

# Reuse the last build
Scripts/screenshots/make_screenshots.sh --no-build
```

A run takes about a minute after the build.

## Elements

`make_elements.sh` exports single parts of the app on a transparent background: every pipeline status
icon (also as a PDF), pipelines, merge requests in different states, badges, the repository tiles and the
jobs from the notification.

```bash
Scripts/screenshots/make_elements.sh
Scripts/screenshots/make_elements.sh --no-build
```

`GitLab/Debug/ScreenshotElements.swift` lists the elements and the app draws them with its own
views. To add one, add a line to `elements`. PNGs are trimmed to the object and its shadow. Files that
look the same in light and dark are in `Screenshots/elements/`, the others in `light/` and `dark/`.

## App Store images

```bash
python3 Scripts/make_store_screenshots.py
```

This puts a caption above the captures at 2880x1800. The captions are in one table at the top of the script.
It uploads nothing.

## Options

These are for `make_screenshots.sh`; `make_elements.sh` only has `--no-build` and `--help`.

```
--state NAME     Limit to one state; repeatable.
--skip-frames    Skip the versions composed on a backdrop.
--no-build       Reuse the app in SCREENSHOT_DERIVED.
-h, --help       Show the options.
```

| Variable | Default | Purpose |
| --- | --- | --- |
| `SCREENSHOT_OUT` | `./Screenshots` | Output root |
| `SCREENSHOT_DERIVED` | `$TMPDIR/merger-screenshots` | DerivedData and logs |

## Prerequisites

- Xcode and a Retina display.
- Python 3 with Pillow: `python3 -m pip install --user Pillow`.
- Screen Recording permission for your terminal, in System Settings > Privacy & Security.

You can keep using the Mac during a run. The app opens in the background and does not take the keyboard.
The script captures only the app's own windows.

## How the states are made

The app reads `MERGER_SCREENSHOT_STATE` at launch. `GitLab/Debug/ScreenshotState.swift` opens the window and
`GitLab/Debug/ScreenshotData.swift` holds the invented requests, people and repositories. All of it is inside
`#if DEBUG`, so a Release build ignores the variable.

In a screenshot state the app keeps its database in memory and makes no requests to GitLab, GitHub or the App
Store. The script builds with the bundle id `com.stefkors.GitLab.screenshots` and without the widgets, so the
data of an installed copy is not touched.

macOS only opens the menu bar window on a click, so the script shows the same view in a window of its own.
That window is see-through: `capture_scene.swift` captures it together with the gradient the app puts behind
it, and nothing else on the screen. `glass.py` then cuts the window out of that picture.

The desktop widgets are not part of the set, because they live in an extension that only macOS can start.

To add a state, add a case to `ScreenshotState` and a line to `STATES` in the script.

## Output

```
Screenshots/
  app-icon-1024.png
  mac/{light,dark}/01-list.png ...
  composed/mac/{light,dark}/01-list.jpg ...
  elements/{light,dark}/request-approved.png ...
  store/mac/01-list.png ...
```

The script stops with an error if the build fails, the app does not show its window, or a capture is one
flat colour.
