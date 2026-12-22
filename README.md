# Account Rewind for Telegram iOS

Someone signs in to Iris’s account, changes her profile, joins two groups and sends the same link to three friends. Iris ends the session. **Account Rewind** shows what that session changed and lets her choose what to undo.

| End the session | Review changes | Compare profiles | Check recipients | See the result |
|:---:|:---:|:---:|:---:|:---:|
| ![New login notice](Preview/login.jpg) | ![Account Rewind after ending a Windows session](Preview/overview.jpg) | ![Current profile and profile before login](Preview/profile.jpg) | ![Messages sent to three people](Preview/sent.jpg) | ![Changes applied](Preview/result.jpg) |

**Watch the 24-second demo** · [Light mode](https://github.com/lizzzzis/Account-Rewind/blob/main/Demo/Account-Rewind-Light.mp4) · [Dark mode](https://github.com/lizzzzis/Account-Rewind/blob/main/Demo/Account-Rewind-Dark.mp4)

This independent SwiftUI and Metal prototype runs offline with fictional data. It requires no Telegram account or API keys. Session attribution and changes to other people’s copies of messages are simulated locally. A production version would require Telegram server support.

## Run on iPhone Simulator

Open **AccountRewind.xcodeproj** in Xcode. Select the **AccountRewind** scheme and an iPhone 17 Pro simulator, then press Run. The demonstration uses the iOS 27.2 runtime with Xcode 27.2 on Apple silicon. No package downloads or signing credentials are needed for Simulator.

1. Watch the two group joins and three matching outgoing previews in Chats. Tap **No, it’s not me!** in the login notice to end the simulated Windows session.
2. Choose **Review Account Changes** to see changes attributed to that session. The profile, folders and archive are selected by default. Tap the info button to see the limits.
3. Tap the arrow beside **Restore Profile** to compare the current name, photo, bio and phone number visibility with the profile before login. **Done** closes the comparison and keeps your selection. Use the checkmark to include or exclude the profile.
4. **Leave 2 Groups** and **Delete 3 Messages** are independent opt-ins. Tap the message row to inspect the recipients, then tap **Done**. Select the circle at the right to remove the sent messages from both copies in this demo.
5. Choose **Review Changes**. **Cancel** returns to the same selection. **Apply Changes** commits the reviewed set once. The result shows just the actions performed. Deleted chats and files cannot be recovered.
6. Use **Back to Chats** to check the inbox. Under **Edit** you can replay the incident, switch appearance (System, Light, Dark) or try alternative demo scenarios. If you choose **Later** after sign-out, the notice in Chats opens the review again.

## Implementation

- **App/Archive.swift** holds the synthetic account, login snapshot, staged activity, revision checks and recipient copies. Only the ended session can be reviewed. Later independent edits and stale requests are excluded or rejected.
- **App/Store.swift** coordinates selection, confirmation and playback. During sheet dismissal the comparison reads from the pre-commit snapshot. The final state is revealed by the wave, keeping the previous and restored profiles distinct.
- **App/Screens.swift** contains the native SwiftUI chat list, sheets and results. **Motion.swift** provides touch feedback, particles, local photos and visual components. **RBWave.metal** draws the moving mask, refraction and mint rim. Reduce Motion or an unavailable shader uses a simpler transition.
- **Tests** and **UITests** cover selection, cancellation, reduced motion, stale changes, simulated errors, optional message deletion and both appearance paths. Use Product → Test in Xcode.

## Record a demo

The two 24-second demos use the original opening through the tap on **Review Account Changes** (about 6.7 seconds). The rest comes from a new recording of the app on an iPhone 17 Pro simulator. Both recordings play at their original speed.

The recording script captures a full run in one take. Demo mode calls the same actions as the interactive controls, including opening the profile comparison and the sent message list. The app renders the taps and the wave. The presentation script draws the phone, background and camera moves.

Run `zsh Presentation/Record.command both` from the project directory for both themes. Replace `both` with `light` or `dark` for one theme. The script creates a temporary simulator, saves the recordings and square 60 fps videos under Movies, then deletes that simulator. Capture timing may vary slightly.

The default export uses H.264 at 1440 × 1440. For a square HEVC master at 3840 × 3840, run `REWIND_SIDE=3840 zsh Presentation/Record.command both`. The app capture retains the simulator’s native resolution of 1206 × 2622. The renderer composes the device and background at the requested output size.

## Limits and sources

Rewind only covers the ended session. It cannot recover deleted chats or files. Leaving groups and deleting sent messages for both sides require separate opt-ins and a final confirmation. No actions reach real accounts.

[Simulator test results](Verification.txt) · [Image credits and Telegram-iOS references](CREDITS.md)
