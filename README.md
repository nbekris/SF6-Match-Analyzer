# SF6 Analyzer

## Installation

1. Close Street Fighter 6. In Steam, right-click the game and select **Manage → Browse local files**. Keep the folder containing `StreetFighter6.exe` open.
2. If you already have REFramework working, skip to step 3. Otherwise, download `SF6.zip` from [REFramework releases](https://github.com/praydog/REFramework/releases/latest) and extract `dinput8.dll` beside `StreetFighter6.exe`.
3. Download [SF6Analyzer-v1.2.2.zip](https://github.com/nbekris/SF6-Match-Analyzer/releases/download/v1.2.2/SF6Analyzer-v1.2.2.zip). Extract the `reframework` folder into the game folder. Merge it with any existing folder. Check that `reframework/autorun/SF6Analyzer.lua` exists.
4. Launch the game and press **Insert** to open REFramework. Expand **Script Generated UI → SF6 Analyzer**.
5. For offline Versus, open **General → Switch to offline Versus**, set the rounds to win, then select **Start Versus tracking** before round one. For Training Mode, select **Start training capture**.

## Match history and settings

- Review the last 50 saved matches and adjust overlay settings.
- Use **F6/F7** to change rounds, **F9** to switch views and **F8** to close.

## Career statistics

- Press **F5** for lifetime statistics and **F4** for performance trends.
- Filter by player, character or matchup.

## Combat metrics

- Compare damage, combos, anti-airs and punishes.
- Check attack coverage and estimated whiffs on the dashboards.

## Synchronization

- Match analysis opens with the rematch menu, including after skipped outros.
- Press **F10** when the menu appears to record a timing marker.
