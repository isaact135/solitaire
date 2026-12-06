# App Store listing

Everything to enter in App Store Connect for version 1.1. Images are in `screenshots/` and `creative/`. All of them are opaque PNGs, because App Store Connect rejects images with transparency.

## App Information

- **Name:** whichever name App Store Connect accepted (Ace of Hearts Solitaire, Quiet Solitaire or Tidy Solitaire).
- **Subtitle:** `Classic Klondike card game`
- **Category:** Games, with the subcategories Card and Casual.
- **Content rights:** No, the app doesn't contain, show or access third-party content.
- **Age rating:** answer None or No to every question. It should come out as 4+.
  - **Simulated gambling:** Vegas scoring shows the score in play dollars (for example -$52). There is no betting, no wagering, no prizes and no real money. Decide this answer yourself before submitting the build with Vegas scoring; it is not decided here.

## App Privacy

- **Privacy Policy URL:** `https://isaact135.github.io/solitaire/privacy/`
- **Data collection:** choose "No, we do not collect data from this app". The listing then shows "Data Not Collected".

## App Compliance

These declarations are for the China mainland storefront.

- **AI-Generated or Synthetic Content:** No. The app has no AI features: no chatbot, no image, video or voice generation, and no face editing.
- **Security Assessment:** No. It's required only for apps that distribute AI-generated content or offer end-to-end encrypted messaging.

## Pricing and Availability

- **Price:** your choice. A free app needs no extra agreements; a paid one needs the Paid Apps agreement and your tax and banking details.
- **Availability:** all countries, unless you leave out the EU to avoid the trader declaration.
- **Mac and Apple Vision Pro:** turn both off, so the app stays iPhone only.

## Version 1.1

**Screenshots:** upload each folder to its slot, keeping the files in numbered order.

| Slot | Folder | Size |
| --- | --- | --- |
| iPhone with Dynamic Island (medium display), required | `screenshots/iphone-medium/` | 1206 × 2622 |
| iPhone with Dynamic Island (large display) | `screenshots/iphone-large/` | 1320 × 2868 |
| iPhone Duo (outer display) | `screenshots/duo-outer/` | 1398 × 2034 |
| iPhone Duo (inner display) | `screenshots/duo-inner/` | 2853 × 2007, landscape, half open |

- **Medium slot:** it's required, and it only accepts 1206 × 2622 or 1179 × 2556. Upload `iphone-medium` there; a larger size gets the "file dimensions are invalid" error.
- **Large slot:** optional. It gives the biggest iPhones screenshots made at their own size.

**App preview:** `previews/iphone-preview.mp4`, optional.
- **What it shows:** 21 seconds, one uncut take recorded in the app with Vegas scoring. A hint rings a move, the run is dragged across as suggested, which turns over the card underneath, two cards go home ($68 to $78), Auto-Complete appears and finishes the game, and the win screen shows $208.
- **Format:** 886 × 1920, 30 fps, H.264 with silent stereo AAC audio, as Apple specifies for iPhone previews.
- **Where it goes:** the same file fits both iPhone with Dynamic Island slots, medium and large.
- **Poster frame:** set it to about 13.5 seconds, where the Auto-Complete button shows next to the $78 Vegas score. The default is 5 seconds.

**iPhone Duo app preview:** `previews/duo-preview.mp4`, optional.
- **What it shows:** 28 seconds on the inner display, one uncut take. The board starts flat and rearranges around the fold as the phone half-opens (iOS blurs the app for a moment while it resizes). The same moves as the iPhone preview follow, with the drag across the fold, then Auto-Complete and the win screen.
- **Format:** 1920 × 886 landscape, the only shape Apple accepts for Duo previews. The sides continue the felt, not black bars.
- **Where it goes:** the iPhone Duo slots.
- **Poster frame:** about 19 seconds, where the Auto-Complete button shows on the split board next to the $78 Vegas score.
- **iPhone Duo:** the Duo slots are optional until April 2027. From then they're required for apps built with the iOS 27.1 SDK or later, which includes this one. Uploading them now adds an iPhone Duo badge to the product page.

**What's New in This Version** (272 of 4,000 characters). App Store Connect asks for this only if version 1.0 is already on the App Store; if 1.1 is the first version to go live, there is no such field:

```
Vegas scoring: choose it in New Game. Each deal starts at -$52 and earns $5 for every card on a foundation. It's a play score, with no real money involved.
Hints: tap the lightbulb to see a useful move.
Auto-Complete: when every card is face up, one tap finishes the game.
```

**Promotional text** (156 of 170 characters; you can change it at any time without a new version):

```
Classic Klondike with Draw 1 or Draw 3, Standard or Vegas scoring, and a heads-up when you run out of useful moves. No ads, no tracking, no internet needed.
```

**Description** (1,398 of 4,000 characters):

```
Classic Klondike solitaire, made for iPhone. Build each suit from ace to king on a green felt table, at your own pace.

PLAY YOUR WAY
• Draw 1 for a relaxed game, or Draw 3 for traditional Klondike rules
• Drag cards and stacks, or tap a card to send it where it fits
• Take back moves with Undo
• Tap the lightbulb for a hint when you're not sure what to do next
• When the remaining cards can all go home, Auto-Complete finishes the game for you
• Your game saves automatically and picks up where you left off

KNOWS WHEN YOU'RE STUCK
When no move can turn over another card or play one from the deck, the game lets you know, even when the only moves left go in circles. Undo, deal again or keep looking.

STANDARD AND VEGAS SCORING
In Standard scoring, earn points for building the foundations and turning over cards, lose some for taking cards back or going through the deck again, and earn a time bonus when you finish fast. Or switch to Vegas scoring to start each deal at -$52 and add $5 per card on a foundation—just a play score, with no real money involved.

MADE FOR iPHONE
• Portrait and landscape layouts that fit your screen
• On iPhone Duo, the board splits around the fold when the phone is half open
• Gentle haptics, VoiceOver and Reduce Motion support

NO ADS. NO TRACKING.
No accounts, no ads and no internet connection needed. The app doesn't collect any information about you.
```

**Keywords** (93 of 100 characters). Words already in the name and subtitle count on their own, so they aren't repeated here:

```
patience,offline,no ads,relaxing,casual,puzzle,brain,logic,deck,tableau,solo,draw,timer,score
```

- **Support URL:** `https://isaact135.github.io/solitaire/support/`
- **Marketing URL:** leave blank.
- **Copyright:** `2026 Isaac Torres`

## Header and Search Results

These are optional artwork that iOS 27 and later shows on the product page and in search results. Upload them under Product Page Information, in the Header and Search Results tab. They don't need a new app version.

- **Header:** `creative/header.png` (3840 × 1646), the icon's four aces on felt. The aces sit inside Apple's art safe area, so narrower screens crop only felt and the decks at the sides.
- **Search results:** `creative/search-results.png` (1920 × 1280), a real game on the unfolded iPhone Duo. Apple recommends showing actual gameplay here.

## App Review Information

- **Sign-in required:** No.
- **Contact information:** your name, phone number and email. Only Apple sees these.
- **Notes:**

These are the notes drafted on 2026-12-01 after the 5.6 rejection, updated for 1.1 with scoring, hints and auto-complete. Fill in the devices you tested, and delete anything that isn't true before you save them.

```
ABOUT THE APP
A single-player Klondike solitaire game for people of all ages who like classic card games. No sign-in is needed. There are no ads, in-app purchases or subscriptions. The app works entirely offline, uses no outside services and collects no data. Its features are the same in every region. Nothing is unlocked or switched on later.

HOW TO SEE EACH FEATURE
1. Draw 1 or Draw 3, and Standard or Vegas scoring: tap +, choose one of each, then tap Deal Cards.
2. Moving cards: drag a card or a run of cards. Or tap a card to send it where it fits.
3. Drawing: tap the face-down pile at the top left. When it is empty, tap the circular arrow there to turn the waste back over.
4. Undo: tap the curved arrow.
5. Saving: close the app during a game and reopen it. The game continues. The clock pauses in the background.
6. Scoring: choose it each time you deal (step 1). Standard is classic Klondike scoring. The score drops 2 points for every 10 seconds of play, so it can go down when no card moves. Winning adds a time bonus. Vegas shows the score in play dollars: each deal starts at -$52, gains $5 for each card put on a foundation and loses $5 for each card taken back off one. Vegas has no time penalty or bonus, and the score can stay below zero. No real money, betting or purchases are involved.
7. Hints: tap the lightbulb. Rings show a suggested move and fade after about 3 seconds. If no move helps, the "No useful moves left" message appears.
8. "No useful moves left" message: it also appears by itself when no sequence of moves can turn over a card or play one from the deck. It depends on the deal and often takes 60 moves or more. Draw 3 usually gets there sooner. Keep making moves and drawing until it appears.
9. Auto-Complete: once every remaining card is face up in the columns and can go straight to the foundations, an Auto-Complete button (sparkles) appears below the board. Tap it to finish the game.
10. Win screen: it appears by itself when all 52 cards are on the four foundations. There is no shortcut.
11. Portrait and landscape: rotate the phone and the board resizes to fit.
12. iPhone Duo, iOS 27.1 or later: unfold the phone and hold it so the fold runs top to bottom on the screen. Fold it halfway, and the board splits so that no card sits on the fold. Open it flat, and the board comes back together. Only the layout changes. The rules, scoring and controls stay the same.
13. Accessibility and haptics: VoiceOver and Reduce Motion are turned on in Settings. The phone gives a light tap with each move.

DEVICES TESTED
[FILL IN: each device and iOS version you tested on]

AVAILABILITY
The app is designed only for iPhone. Mac and Apple Vision Pro are turned off.
```

## Version Release

Choose **Manually release this version**, so you pick the moment it goes live after approval.
