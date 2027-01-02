# Streaks, top bar and shop

## What the research says

| Finding | What Detour does |
| --- | --- |
| Duolingo split the streak from the daily goal, so one lesson keeps it: +3.3% day-14 retention, over 40% more learners on 7+ day streaks. ([source](https://blog.duolingo.com/improving-the-streak)) | Any one detour keeps the streak, even a 15-minute one. |
| Two freezes instead of one: +0.38% daily actives. ([source](https://blog.duolingo.com/how-duolingo-streak-builds-habit)) | Hold up to two. They are used automatically. |
| A celebration after extending a streak: +1.7% new learners active a week later. (same source) | The completion screen celebrates, and milestones get more. |
| Retention is most fragile in the first seven days. ([source](https://www.lennysnewsletter.com/p/behind-the-product-duolingo-streaks)) | First milestones are at 3 and 7 days. |
| A broken streak lowers motivation, more so when people blame themselves; a chance to repair it softens that. ([source](https://www.colorado.edu/business/faculty-research/2023/04/19/or-track-how-broken-streaks-affect-consumer-decisions)) | Nothing ever says "you lost your streak". The longest streak stays on show. |
| Friend streaks: learners with one are 22% more likely to finish their daily lesson. ([source](https://blog.duolingo.com/product-lessons-friend-streak/)) | Every friendship has one, with nothing to set up. |

These are mostly Duolingo's own figures, for a five-minute lesson at home. Going outside asks for more, so watch whether daily is too much.

Lines we don't cross: coins are never sold, no random paid rewards, no guilt in notifications, and reminders stop after a week without a visit.

## Rules

- A day counts once any detour is completed on it, by the phone's calendar. The app sends its zone in `X-Detour-Timezone`; missing or unknown means UTC.
- The streak stays alive through the day after the last counted day.
- A missed day uses a freeze if you hold enough to cover the whole gap. Frozen days keep the streak but don't add to it. If you can't cover the gap, no freeze is used.
- Buying a freeze after a miss repairs the streak, if it now covers the gap and no new detour has started a fresh one.
- Everyone starts with one freeze, holds at most two, and can buy one for 50 coins. Every 7th day gives one.
- Milestones pay coins on the day they are reached: 3 → 20, 7 → 50, 14 → 80, 30 → 150, 50 → 200, 100 → 400, 200 → 500, 365 → 1000.

### Friend streaks

- Every accepted friendship has one. A day counts when both of you finish any detour on it, each by your own phone's calendar, starting the day you became friends.
- A freeze on either side holds the day without adding to it. There are no separate friend freezes.
- It lasts until the day is over for both of you. Unfriending ends it.
- It is worked out from both people's streak days, so nothing extra is stored but the last zone each phone sent.

## API

`StreakStatus = {current:int, longest:int, doneToday:bool, today:"YYYY-MM-DD", freezes:int, maxFreezes:int, freezePrice:int, days:[{day:"YYYY-MM-DD", kind:"quest"|"freeze"}], nextMilestone:{days:int, coins:int}?}`. `days` is the last 120 days, oldest first.

- `GET /streak` → `StreakStatus`
- `POST /shop/freeze/buy {}` → `StreakStatus`; 409 `not_enough_coins`, 409 `freezes_full`
- `POST /sessions/:id/complete` also returns `streak: {current:int, extended:bool, milestoneCoins:int, freezeEarned:bool}`. `extended` is true only for the first completion of the day; a replayed completion returns false, 0, false. `coinsAwarded` stays quest coins only.

- `FriendStreak = {current:int, longest:int, youDone:bool, theyDone:bool, today:"YYYY-MM-DD", days:[{day, kind}]}`, on every friend in `GET /friends`. `days` is the last 7 days you both kept; `today` is the earlier of your two days.

## Layout

- Every tab has the same top bar: streak and coins on the left, your profile on the right. The wordmark leaves Home.
- The last tab becomes Memories. Account, alien name, reminders, calendar and subscription live behind the profile button.
- Shop: try a coat on in the room before buying it.
