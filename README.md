# Forward

Forward is an iOS app for keeping track of events you are looking forward to.
Add an event with an emoji and date, watch the countdown, and revisit past events.

The app's user-facing name is **Forward**, matching the Xcode project, app target,
and main scheme. The GitHub repository URL and legacy local-store name retain
FutureJoy for compatibility.

## Features

- Create events for today or a future date, with a preset or custom emoji,
  optional location, and notes.
- Browse **Future** events in date order, with the nearest event first, or switch
  to **Past** to see archived events with the most recent first.
- Open an event for a detailed countdown and edit its title, emoji, date,
  location, or notes. Edit a past event while keeping its date, or choose
  a different date. Events dated before today stay in Past. Events rescheduled
  to today or later appear in Future.
- Delete one event or select several and confirm a bulk deletion.
- Keep events across launches with SwiftData. Normal mode attempts CloudKit;
  simulator sample mode uses isolated local stores.

## App walkthrough

```mermaid
flowchart LR
    Future[Future events] --> Create[Add New Event]
    Create --> Save[Choose name, date and emoji]
    Save --> Future
    Future --> Detail[Event details and editing]
    Future <--> Past[Past events]
    Past --> Detail
```

Tap **Add Event** to open the event form. On iPhone Duo, a compact Liquid Glass
toolbar has **+** above **Select** at the lower right. On the folded display it
sits near the physical right edge when the corner below the status controls is
clear. In unfolded landscape, the toolbar sits near the physical right edge
with a safe inset, and the event cards extend toward it with a consistent gap.
Narrow Duo displays use tighter card spacing. Both actions are available from
Future and Past, and Select is disabled when the active list is empty. Other
iPhones use **+ Add** in the header and also
show an inline **Add New Event** button when Future has no events. Past shows
its own empty-state message.
The creation form has one scrolling column that grows with Dynamic Type. Tap
**Event Date** to open the calendar in the same sheet, choose a date, and tap
**Done** to return to the draft. While editing text, use **Hide Keyboard** to
return to the form actions. **Create Event** saves the draft, and **Cancel**
closes the sheet without saving.
Tap **Forward** to return the current list to the top. Use **Select** for bulk
deletion. On Duo, the lower-right toolbar switches to **Cancel (×)** above
**Trash**. The title changes to **Select Events**, then **1 Selected**,
**2 Selected**, and so on. Tap the title to scroll to the top without losing
your selection. **Cancel** restores **Forward** and **Add / Select**.
**Trash** is disabled until you select an event and opens a confirmation
before deleting. Other iPhones show **Cancel** and **Trash** in
the header and keep **Add Event** available during selection.
Opening, cancelling, or saving creation preserves the active tab and any selections.
Events created from Past appear in Future when you switch back to it.
Tap a card to open its details and use the edit control to make changes.
Switch to **Past** to review archived events. Events before today are archived
when the list refreshes on startup or when returning to the home screen; today's
events stay in Future. Use the [Typical sample profile](#simulator-sample-data)
to explore both lists without entering your own events.

## Requirements

- A Mac with **Xcode 26.1.1**, the toolchain pinned by CI and used for local
  verification. Older Xcode versions are not verified.
- **iOS 26.1 or later** on the destination device; the project deployment target
  is iOS 26.1. CI uses the iOS 26.1 simulator runtime and an iPhone 17.
- Git to clone the repository. There are no third-party package dependencies to
  install.

In Xcode Settings, open **Components** and install the iOS 26.1 simulator runtime
if it is missing. Confirm the selected command-line toolchain and runtimes:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -version
xcrun simctl list runtimes
```

If Xcode is installed elsewhere, adjust `DEVELOPER_DIR` to that installation's
`Contents/Developer` directory.

## Build and run locally

```sh
git clone https://github.com/hn374/FutureJoy.git
cd FutureJoy
open Forward.xcodeproj
```

1. Select the shared **Forward** scheme and an iOS 26.1 or later simulator.
2. Use the **Debug** build configuration (the scheme's Run default).
3. For fictional data, enable `--sample-data` under **Product → Scheme → Edit
   Scheme → Run → Arguments** as described [below](#simulator-sample-data).
   Leave it off to use normal persistence.
4. Choose **Product → Run** (`⌘R`). The home-screen heading is **Forward**.

Simulator builds use the default simulator signing and do not require Apple
credentials. Keep signing enabled so normal-mode CloudKit initialization has
the app's entitlements.

For a compile-only simulator check from the repository root (no simulator boot):

```sh
xcodebuild build -project Forward.xcodeproj -scheme Forward \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/ForwardDerivedData
```

### Schemes and device setup

| Scheme | Purpose and current status |
| --- | --- |
| **Forward** | Shared, supported app scheme. Use it for running, building, and testing. Includes `ForwardTests` and `ForwardUITests`. |
| **Forward Dev** | Additional target/scheme that may appear in Xcode. It currently excludes the app entry point, model, and views from target membership; use Forward for development. |

To run on a physical device, select your own development team under the Forward
target's **Signing & Capabilities** and configure signing for a bundle identifier
and iCloud container you control. The repository currently references
`Hoang.Forward` and `iCloud.Hoang.Forward`; the container in
`Forward/Utils/NormalEventStorage.swift` and the iCloud entitlement must agree if you change
it. Physical-device signing and CloudKit sync need separate verification with
your developer account. Sample mode is available only in Debug simulator builds.

### App icon

Both devices use the `AppIcon` Single Size catalog. The 1024 px default and dark
sources share the same double-chevron geometry. iOS and iPadOS apply the user's
Home Screen tint automatically.

The artwork was drawn for Forward in Core Graphics from new paths and gradients
using [issue #9's concept 18](https://github.com/hn374/FutureJoy/issues/9#issuecomment-6709157919)
as a visual reference. Review of distribution rights and trademark clearance
remains open.

## Project structure

```text
Forward.xcodeproj/        Project and shared Forward scheme
Forward/
  ForwardApp.swift        App entry point and normal persistence setup
  Models/                SwiftData Event model
  ViewModels/            Event lists, archiving, selection, and mutations
  Views/                 Home, event cards, creation, and detail/edit screens
  Development/           Simulator-only sample profiles and stores
  Utils/                 Event storage, read-only recovery, and input helpers
  Assets.xcassets/       App icons and colors
ForwardTests/            Unit, persistence, behavior, and opt-in benchmark tests
ForwardUITests/          UI interaction and launch tests
.github/                 CI workflow and local CI test script
```

The app uses SwiftUI with a view model coordinating event queries and mutations
through SwiftData's `ModelContext`. `Forward/tech_design.md` is an older design
note; some of its feature, setup, and testing descriptions predate the current
implementation.

## Home Screen widgets

Touch and hold the iOS Home Screen, choose **Edit → Add Widget**, then look for
**Forward**. The small **Next Event** widget opens the nearest event. The medium
**Upcoming List** widget shows up to three events and opens the one you tap.
Both show the event date and a calendar-day countdown. An event on the current
day shows **Today** until local midnight. When the list is empty, tap the widget
to open the event creation sheet.

Open Forward once to load widget data. Forward republishes after event changes
and when it refreshes its primary store. WidgetKit schedules Home Screen
refreshes. Simulator sample and storage-test modes leave the normal widget
data alone, so use a dedicated simulator and launch Forward normally to test
the full widget flow.

On a physical device, signing must include the same App Group
(`group.Hoang.Forward.widgets`) for the Forward app and the
`Hoang.Forward.Widgets` extension. The group holds only a local snapshot of
event IDs, titles, emojis, and dates. Forward continues to use its original
SwiftData store and private CloudKit configuration.

## Data storage

Forward saves events in the existing SwiftData store backed by the private
CloudKit database `iCloud.Hoang.Forward`. Offline editing works while the local
store is available. If Forward cannot open or read it at startup, choose **Retry**
to resume editing. A successful open alone cannot confirm cross-device sync.

If an earlier version saved events in `Documents/FutureJoy.store`, choose
**View older on-device events** on Home or the startup error screen. These
events are read-only and stay separate from Home. Use **Retry reading older
events** if that file is unavailable. [ADR 0001](docs/adr/0001-read-only-event-recovery.md)
explains why automatic import could duplicate events or bring back deleted ones.

Past events are archived records, not deleted records. Explicit deletion removes
the selected events after confirmation. Sample mode never imports normal data
and disables CloudKit; its separate store paths and reset behavior are documented
[below](#simulator-sample-data).

## Running tests

For every test run, including Xcode's Test action, use a **disposable simulator
signed out of personal iCloud**. Tests reset sample profiles and create or delete
fictional events in isolated stores. Avoid a simulator containing data you want to
keep. Follow the simulator capacity guidance below before starting a run.

Use the shared **Forward** scheme. In Xcode, open the Test navigator to select
individual tests or choose **Product → Test** (`⌘U`) to run the scheme's full
inventory. This includes UI launch/performance tests and opt-in benchmarks that
are excluded from the CI gate. The [CI section](#continuous-integration) provides
the command for reproducing that smaller gate locally.

For functional unit tests from the terminal, choose a disposable simulator signed
out of personal iCloud, find its identifier with `xcrun simctl list devices
available`, and replace `<SIMULATOR_ID>`:

```sh
xcodebuild test -project Forward.xcodeproj -scheme Forward \
  -configuration Debug \
  -destination 'platform=iOS Simulator,id=<SIMULATOR_ID>' \
  -parallel-testing-enabled NO \
  -only-testing:ForwardTests \
  -skip-testing:ForwardTests/EventListBenchmarkTests
```

For UI tests, replace the last two options with `-only-testing:ForwardUITests`.
To run only the opt-in measurements, use
`-only-testing:ForwardTests/EventListBenchmarkTests` instead. Benchmarks provide
measurements for controlled comparisons, not a timing pass/fail budget.

On a shared Mac, inspect `xcrun simctl list devices` and coordinate with other
users or tasks before starting a simulator or test run. The commands here use one
explicit destination with parallel testing disabled. Do not run competing tests
on the same simulator or shut down another user's device to make room.

### Testing storage recovery

In a Debug simulator run, enter `--storage-test-run` and a fresh UUID as
separate launch arguments. Add `--seed-legacy` to create a fictional older
event on the first launch.
Use `--empty-legacy` for an empty database or omit both flags for no legacy
file. Reuse the UUID across launches to retain that run's two local paths.
Leave sample mode off. Add `--fail-primary-open`, `--fail-primary-read`, or
`--fail-legacy-read` to exercise startup and recovery errors. Use
`--fail-past-list-read` to exercise Home’s Retry after switching to Past.
Add `--fail-once` to let each failed operation succeed on Retry.
These local simulations do not exercise cloud sync.

## Continuous integration

**iOS CI / Build and test** runs for pull requests targeting `main`, pushes to
`main`, and manual dispatches. It uses the standard `macos-15` hosted runner,
Xcode 26.1.1, and a fresh iPhone 17 simulator running iOS 26.1. The shared
**Forward** scheme builds the app and both test targets without user-local schemes.

The gate runs all `ForwardTests` except the opt-in `EventListBenchmarkTests`.
The focused UI tests are:

- `EventStorageRecoveryUITests` (all four cases)
- `EventCreationAccessibilityUITests/testMonthFirstThenYearSavesSelectedDayAfterRelaunch`
- `EventCreationAccessibilityUITests/testYearFirstThenMonthRetainsDraftWhenReopened`
- `EventCreationEmojiUITests/testCreateEventWithCustomEmojiPersistsAndCanBeEdited`
- `SimulatorSampleDataUITests/testProfilesSwitchPersistAndResetIndependently`
- `SimulatorSampleDataUITests/testSampleEditsAndDeletionPersistUntilExplicitReset`
- `SimulatorSampleDataUITests/testSwitchingModesAndResetPreserveNormalEvents`
- `SimulatorSampleDataUITests/testArchivedNotesEditKeepsDateAndPersistsInPast`
- `SimulatorSampleDataUITests/testArchivedDateEditReordersPastAndPersists`
- `SimulatorSampleDataUITests/testInvalidAndCancelledPastEditsPreserveOriginalData`
- `SimulatorSampleDataUITests/testArchivedEventRescheduledToFutureMovesListsAndPersists`
- `SimulatorSampleDataUITests/testArchivedEventRescheduledToTodayMovesListsAndPersists`

Additional local regression coverage includes `EventDeleteConfirmationUITests` for single
and bulk delete confirmation, cancellation, and persistence, plus `PersistentHeaderUITests` for persistent
creation, draft cancellation, selection, empty/Past states, and accessible touch
areas, plus `ListSwitchingUITests` for scroll reset and title scrolling.
On unfolded Duo in landscape, confirm that vertical swipes from the cards and
the blank right gutter scroll the active Future or Past list. Gutter swipes
should leave Add and Select inactive. Tap each action to verify it still works.
Tap the Forward title to scroll the active list to its beginning with a brief
ease-in-out transition; Reduce Motion makes that reset immediate. The title
announces “Forward, scroll to top” while browsing. In Duo selection mode it
announces the selected count and scroll action, including at zero.
Title regression tests check both long lists return to their original top, repeated activation, and
empty/short list stability. For motion verification, use the Busy sample profile
in both tabs: tap the title from the middle and bottom, interrupt with a drag,
and tap again during the transition. Repeat with Settings → Accessibility →
Motion → Reduce Motion enabled. On a physical device, also use VoiceOver to
activate the title (VoiceOver is unavailable in Simulator).
Confirm the first event is fully visible, selection survives, and switching
tabs still resets to the destination's top.

Switching Future or Past fades in the destination list from the top. With
the Busy sample profile, switch in both directions while scrolled and tap
the tabs in quick succession. Check that only the last selected list is
visible. Repeat with Empty and Archive-heavy, and confirm that enabling
Reduce Motion makes the switch immediate. On a physical device, activate
each tab with VoiceOver and check that focus stays on the activated tab.

On unfolded iPhone Duo in portrait, check that the Forward title sits in the
upper-left of the purple header, clear of the status indicators, at standard and
largest Dynamic Type. Tap the title after scrolling and verify that Future and
Past still switch lists from their positions on the right. Use the regular Home
launch for this check so Home owns the area above the tabs.
Run `EventCreationAccessibilityUITests` for creation and calendar coverage at
standard and largest Dynamic Type. On iPhone Duo, run the suite on the iOS 27.2
SDK in both the Closed and Open poses. Check the active display before each run
and use Device Hub to fold and unfold with the same keyboard or calendar open.
Verify that the draft text and selected date survive a round trip.
Check the Duo toolbar in Closed, Open portrait and Open landscape at standard
and largest Dynamic Type in both tabs. Verify Add above Select while browsing
and Cancel above Trash while selecting, with 44-point targets and clearance
from the system indicators, last card and full feedback banner. Check that
entering and leaving selection keeps both tabs and cards in place, preserves
card width, and shows the count only in the title. Trash stays disabled when
nothing is selected. In Open landscape, check that both lists' cards have
the same right edge and that their trailing actions clear the toolbar. Check
symbol contrast with the system glass and accessibility settings. Fold and
unfold with selected rows and again with an open, unsaved draft, then verify the
active tab, selected rows, and draft fields.
On a physical Duo, check VoiceOver activation of **Add Event**, **Select**,
**Cancel**, and **Trash**.
On a standard iPhone, smoke-test the header actions and empty Future inline Add.
Other UI cases and template UI launch/performance tests are outside this initial gate.
Simulator boot overlaps the build; the script waits for boot to finish before
starting tests. Tests run serially on one simulator. The script checks the results
to ensure that every selected UI test and the required functional unit inventory actually ran
and passed, and benchmarks did not run. Update that inventory in
`.github/scripts/ios-ci.sh` when intentionally renaming or removing unit tests.

No Apple credentials or repository secrets are required. Simulator signing stays
enabled for CloudKit initialization, but the runner has no personal iCloud account.
These checks do not verify cloud sync. The **forward-test-results** artifact
retains build logs and any test logs, screenshots in `.xcresult`, and result JSON
produced for seven days, including on failures. Logs and artifacts are public;
use fictional test data only. New PR commits cancel older runs for that PR; jobs
time out after 45 minutes.

To run the same build and test commands locally, from the repository root:

```sh
# Use Xcode 26.1.1 and a disposable simulator signed out of iCloud.
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
export SIMULATOR_ID=$(xcrun simctl create "Forward CI Local" \
  com.apple.CoreSimulator.SimDeviceType.iPhone-17 \
  com.apple.CoreSimulator.SimRuntime.iOS-26-1)
export RUNNER_TEMP=$(mktemp -d)
xcrun simctl boot "$SIMULATOR_ID"
bash .github/scripts/ios-ci.sh
# After inspecting the results, remove only this disposable simulator.
xcrun simctl shutdown "$SIMULATOR_ID"
xcrun simctl delete "$SIMULATOR_ID"
```

Inspect the run in GitHub's Actions tab and download **forward-test-results** to
open `ForwardTests.xcresult` in Xcode. A missing toolchain/runtime fails during
simulator preparation; check the runner's installed software before updating the
pinned versions. Build failures are in `forward-build.log`; test failures are in
`forward-tests.log` and the result bundle when produced. For local clipboard UI
failures, avoid simultaneous simulator test runs with shared clipboard syncing.
The manual trigger appears after the workflow reaches the default branch.

## Simulator sample data

Use the **Forward** scheme with a **Debug** build on an iOS simulator. In Xcode,
open **Product → Scheme → Edit Scheme → Run → Arguments**, then add and enable:

```
--sample-data
```

Choose a dataset from the **Profile** menu above the app. The banner stays
available while viewing event details. Switching profiles saves changes already applied to the current dataset and
returns to a fresh home screen. Save an open editor before switching if you
want to keep its draft.

| Profile | Initial data |
| --- | --- |
| Empty | No events |
| Typical | Six varied events, including today, upcoming, and archived events |
| Busy | 300 events across dates and categories |
| Edge cases | Eight events with long text, composed emoji, optional fields, and shared dates |
| Archive-heavy | Twenty archived events and one upcoming event |

Sample mode uses separate local SwiftData stores with CloudKit disabled. It never
imports normal app data. Edits, deletions, and events you create stay with each
profile across switches and launches; fixture dates stay unchanged and age
naturally. Typical reuses the original sample store, preserving existing edits.

Typical is selected on each launch by default. To launch another profile directly,
add two argument entries in Xcode (the flag and its value):

```
--sample-profile
empty
```

Allowed values are `empty`, `typical`, `busy`, `edge-cases`, and `archive-heavy`.
An unknown or missing value shows a diagnostic instead of opening another store.
Profile selection alone does not activate sample mode; `--sample-data` is required.

Use **Reset profile** and confirm the named profile to replace only its events
with the original fixtures dated relative to today. Other profiles stay unchanged.
For automated runs, also enable:

```
--reset-sample-data
```

This resets only the launch-selected profile. Disable the reset argument after
that launch to preserve subsequent changes. The reset argument alone does nothing.

Remove `--sample-data` and relaunch to return to the normal app and its existing
data. Release builds and physical-device builds ignore all sample arguments and
have no profile controls. Stores live inside the simulator app's sandbox at:

- Typical: `Application Support/SimulatorSampleData/Fixtures-v1.store`
- Others: `Application Support/SimulatorSampleData/Fixtures-<profile>-v1.store`

Run the sample tests on a disposable simulator signed out of personal iCloud.
The Debug simulator unit-test host uses an isolated local store.
Replace `<SIMULATOR_ID>` below with that simulator's identifier:

```sh
xcodebuild test -project Forward.xcodeproj -scheme Forward \
  -configuration Debug \
  -destination 'platform=iOS Simulator,id=<SIMULATOR_ID>' \
  -parallel-testing-enabled NO \
  -only-testing:ForwardTests/SampleDataLaunchModeTests \
  -only-testing:ForwardTests/SimulatorSampleStoreTests \
  -only-testing:ForwardUITests/SimulatorSampleDataUITests
```

## Contributing and reporting issues

Report bugs or propose changes through [GitHub Issues](https://github.com/hn374/FutureJoy/issues).
For a bug, include the Xcode and iOS versions, whether sample mode is enabled
(and which profile), steps to reproduce, and the expected and actual behavior.
Use fictional events in screenshots or logs and remove personal data and secrets.

For a contribution, keep the change focused, add or update tests for observable
behavior changes, and describe the change and verification in the pull request.
Run the relevant tests before requesting review; use the CI selection above to
reproduce the automated gate locally when needed. Required CI remains a merge
gate; local checks do not replace it. There is no
separate contribution guide or issue template in the repository at present.

## License

The repository does not currently include a `LICENSE` file. No open-source
license is declared here; adding one requires a decision by the repository owner.
