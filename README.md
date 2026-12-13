# SideSwipe

Swipe through the photos and videos on your iPhone in a Photos-style gallery. Swipe left to mark for deletion, swipe right to keep, then delete everything you marked at once.

## Put it on GitHub (files only, no folders)

1. Create a new repo on github.com.
2. Click **Add file, Upload files** and drag in every file from this zip: all the `.swift` files, `project.yml`, `icon.png` and `README.md`. Commit.
3. Click **Add file, Create new file**. In the name box type `.github/workflows/build-ipa.yml` (typing the slashes makes the folders). Paste in the contents of `build-ipa.yml` from this zip and commit.
4. Open the **Actions** tab. The **Build IPA** run starts by itself. When it finishes, download the `SideSwipe-ipa` artifact and unzip it to get `SideSwipe.ipa`.
5. Sideload it with Sideloadly or AltStore.

## Using it

- Tap **Swipe** in the bottom pill, or tap a photo to start from it.
- Swipe left to mark for deletion, right to keep. The bottom toolbar has the same actions plus Undo.
- **Select** lets you tap several photos and mark them with the trash.
- The red count opens the review list. Delete from Storage asks iOS to delete them (they go to Recently Deleted for 30 days; empty that album in Photos to free the space).
- The ellipsis menu changes the swipe order and resets your swipes.

## Limits

It only sees photos and videos in your Photos library. It can't reach WhatsApp's private storage or Google Photos.

## Change the icon

Replace `icon.png` (1024 x 1024) on GitHub and let the build run again.
