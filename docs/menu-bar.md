# Menu bar

In **All Usage**, click **Customize** beside the gear to edit the list in place.

- Check the readings you want to see. TokenCentral saves changes immediately.
- Drag providers, accounts, or readings to change their order in All Usage and the menu bar.
- Click **Open Settings** to open the settings window's [Display pane](settings.md#menu-bar).
  Your choices are already saved when you come back.
- Click **Done** in the same spot to finish editing. **⌘Z** undoes the last change.
- Click the eye on an account's name to hide it everywhere — All Usage, Priority and the menu bar —
  while it stays signed in and keeps refreshing. Hidden accounts dim in Customize; click the eye
  again to bring one back.

You can also right-click a reading in All Usage and toggle **Show in Menu Bar**.
A [unified reading](dashboard.md#unify-multiple-accounts) is checked if it’s selected on at
least one account where it’s visible. Hidden readings keep their saved choices.

## Style

In **Settings → Display → Menu Bar**, **Style** chooses how the readings render:

- **Accounts** — the default: per-account columns with the provider mark and its account badge.
- **Classic** — the original OpenUsage strip: bare provider glyphs and values, no badges.
- **Bars** — the original compact glyph: up to four progress bars in a square, for the first
  checked readings that have a limit. When nothing checked has a limit, the app icon shows instead.

The same checked readings, order, and width fitting apply in every style.

## Max Accounts Shown

In **Settings → Display → Menu Bar**, choose **1** through **5** or **All**.
The default is **3**. Session and Weekly from the same account count as one.
[Unified accounts](dashboard.md#unify-multiple-accounts) also count as one.

TokenCentral takes the first accounts in All Usage order with readings to show, after
applying **Show Priority Only**. To show an account first, drag it higher in
**Customize**. If space is tight, fewer readings may appear. Your choices stay checked.

## Show Priority Only

Turn on **Show Priority Only** in
**Settings → Display → Menu Bar** to show a checked reading only while it appears under **Running Out**,
**Use It or Lose It**, or **Used Up**. Your choices and order stay the same. When no
checked reading qualifies, the menu bar shows just the app icon.

**Running Out** starts at 30% left by default. Change **Warning** in
[Settings → Alerts → Thresholds](settings.md#thresholds). The same Priority options for
**Burning Fast** and **Use It or Lose It** apply here. Account notices have no reading to show.

## What appears

For a new account, TokenCentral shows whichever of these readings your plan reports.
If Claude reports only Weekly, it appears on its own. If Session becomes available, both appear.

| Provider | Starting readings |
| --- | --- |
| Claude, ChatGPT, Muse Code, Z.ai | Session and Weekly |
| Antigravity | Gemini 5h and Gemini Weekly |
| Amp | Agent Usage and Orb Hours |
| Copilot | Credits for individuals, Org Credits for organizations |
| Devin | Weekly and Extra Usage |
| Grok | Weekly |
| Grok Build | Total Usage |
| Ollama | First available of Session, Weekly, Monthly, or Extra Usage |
| OpenCode | Session, Weekly, and Monthly |
| OpenRouter | Balance |

If none of these readings are available, TokenCentral shows the first available limit or
balance in the provider’s usual order. You can also select history and reset counts.

Once you edit an account’s checkboxes, TokenCentral remembers exactly those choices. Unchecking
everything leaves just the app icon. A selected reading that’s temporarily unavailable shows
a dash. A different limit running low still appears on [Priority](dashboard.md#priority)
and can send a [notification](settings.md#alerts) if enabled.

Readings from one account share a provider icon. Read each pair from top to bottom, then
move right. A value without a partner appears larger. Full names are available in All Usage
and through VoiceOver.

If you have several accounts with one provider, the menu bar icons show account initials.
If initials repeat, TokenCentral uses a second letter or a number.

[Privacy Mode](privacy.md#privacy-mode) shows just the app icon while sharing or recording.
An available [update](updates.md) adds a dot to the app icon, which appears on the left.
Right-click or Control-click the menu bar item for **Settings** and **Quit TokenCentral**.

## Upgrading from 0.8.1

The first time you open the beta, it copies your layout and ignores pins for removed
accounts or readings. You can change the selections in **All Usage → Customize**.

- **App Icon Only** leaves all readings unchecked, even if you had pins.
- **With pins**, just those readings start checked. They can appear even when usage is healthy.
- **Without pins**, **Show Priority Only** starts on. Each existing account follows all its
  reported limits and balances until you edit its checkboxes. Org Credits has no cap, so
  it appears when you turn off **Show Priority Only**.

A saved limit of 1 through 5 becomes **Max Accounts Shown**. Priority now lists readings
based on their status alone.

Going back to 0.8.1 brings back its original pins, order, hidden readings, and menu bar settings.
Returning to the beta resumes your beta layout. Both versions share your accounts, alert
thresholds, and other Priority preferences.
