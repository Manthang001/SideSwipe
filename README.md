# SideSwipe

Swipe through the photos and videos on your iPhone in a Photos-style gallery. Swipe left to mark for deletion, swipe right to keep, then delete everything you marked at once.

## Put it on GitHub (files only, no folders)

1. Create a new repo on github.com.
2. Click **Add file, Upload files** and drag in every file from this zip: all the `.swift` files, `project.yml`, `icon.png` and `README.md`. Commit.
3. Click **Add file, Create new file**. In the name box type `.github/workflows/build-ipa.yml` (typing the slashes makes the folders). Paste in the contents of `build-ipa.yml` from this zip and commit.
4. Open the **Actions** tab. The **Build IPA** run starts by itself. When it finishes, download the `SideSwipe-ipa` artifact and unzip it to get `SideSwipe.ipa`.
5. Sideload it with Sideloadly or AltStore.

## Using it

- The Library grid runs edge to edge under a see-through header, like the Photos app. Oldest is at the top and newest at the bottom.
- **Pinch** to zoom. Pinch out to see more, smaller thumbnails with a label at the start of each month, so you can reach old photos fast. Pinch in for bigger thumbnails.
- The filter button (three lines, top right) shows All Items, Photos, Videos or Screenshots. Photos means still photos without screenshots.
- Tap **Swipe** in the bottom pill, or tap a photo to start from it.
- In the viewer, swipe left to mark for deletion and right to keep. The bottom toolbar has the same actions plus Undo.
- **Select** lets you tap several photos and mark them with the trash.
- The red count opens the review list. Delete from Storage asks iOS to delete them (they go to Recently Deleted for 30 days; empty that album in Photos to free the space).
- The filter menu also has the swipe order and Reset All Swipes.
- Swipe decisions are saved on the phone, so you can stop and continue later.

## Limits

It only sees photos and videos in your Photos library. It can't reach WhatsApp's private storage or Google Photos.

## Change the icon

Replace `icon.png` (1024 x 1024) on GitHub and let the build run again.
