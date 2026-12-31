# Photos

Bundled editorial covers and the storage rules for every other image Detour might show. These files are original generated photographs, not user memories and not crops from the product mockup.

## Bundled assets

SwiftUI / asset-catalog names:

| Asset | Role | Pixels | Bytes |
| --- | --- | ---: | ---: |
| `DetourHero` | Today / quest hero | 1024×1024 | 231,883 |
| `DetourOutdoors` | Outdoors hike cover | 900×900 | 212,819 |
| `DetourFood` | Food / cafe cover | 900×900 | 186,413 |
| `DetourCreative` | Creative photo / sketch walk | 900×900 | 241,661 |
| `DetourCulture` | Public art / architecture | 900×900 | 175,469 |
| `DetourSocial` | Social picnic | 900×900 | 228,928 |
| `DetourSports` | Volleyball | 900×900 | 170,133 |
| **Total** | | | **1,447,306** |

Paths: `ios/Detour/Assets.xcassets/Detour{Hero,Outdoors,Food,Creative,Culture,Social,Sports}.imageset/`.

All seven files are progressive sRGB JPEGs (`sRGB IEC61966-2.1` ICC embedded). Pixel data was converted to sRGB, then re-encoded so EXIF, GPS, camera make/model, C2PA/JUMBF, and other generator metadata are gone. No text, logos, or UI chrome. People shown are adults. Squares are framed so a portrait or landscape edge-to-edge crop still holds the subject.

The image generator’s native square output is 1024×1024. The hero stays at that size (the requested ~1200 square, without upscaling). Category covers are downsampled to 900×900. Combined size is 1.38 MiB, under the ~1.5 MB target.

Load with `Image("DetourHero")` and the matching category name. Map quest categories onto the six covers; use `DetourHero` when a surface needs one shared photograph. These are static brand covers, not proof that a user visited a place.

## Sources and provenance

- **Created:** 29 Dec 2026, original images from the in-app GenerateImage tool (Grok Imagine). Prompted as realistic late-afternoon analog editorial photographs. No reference mockup, screenshot, or third-party photo was supplied to the generator.
- **Not used:** the attached UI mockup, random web hotlinks, Unsplash/Pexels downloads, venue-provider photos, or any user’s journal image.
- **License / reuse:** treat as project-original generated artwork for Detour UI. They are not documentary photos of real named people or specific Berkeley venues. Do not present them as a user’s memory, a live venue photo, or a verified visit.
- **Contact sheet:** none. Each cover was generated separately so tiles would not share seams or mixed scenes.
- **Processing:** ColorSync sRGB match, Lanczos downsample for category covers, libjpeg-turbo encode (hero quality 82, covers quality 80), ICC embed, metadata strip.

If GenerateImage is unavailable in a later pass, replace a cover only with photography you have a written reusable license for, and record author, source URL, license, and date here. Do not hotlink.

## Storage strategy

Keep three image classes separate. Mixing them is what makes fetching and retention expensive and legally messy.

### 1. Static category covers (this bundle)

Ship `DetourHero` and the six category JPEGs in the app. They change only with an app release. Do not fetch them from a network, and do not put them in a user-photo bucket.

Later, if the catalog grows past a handful of covers, host the same owned files on a public CDN with long cache headers and immutable URLs (`/static/covers/outdoors.v1.jpg`). Still no per-user storage. Keep a category-to-asset map in the client so a missing remote cover falls back to the bundled JPEG.

Budget: the current set is already ~1.4 MB. Add a new cover only when a new category ships.

### 2. Venue photos

Venue images from Maps, Places, Yelp, or similar providers are licensed for display under that provider’s terms. Those terms usually forbid scraping, long-term copies, and using the photo as your own CDN object.

Actionable rules:

- Render venue photos only through the provider SDK or the short-lived URL the provider returns for that request.
- Keep attribution and any required logo on screen.
- Do not write venue bytes to disk, Application Support, a shared cache, or object storage.
- Do not proxy-and-store venue photos on Detour servers “for performance.”
- Memory and URL caches must honor the provider TTL; when the URL expires, fetch again or drop the image.
- If a venue has no permitted photo, show the matching **category cover** (`DetourFood`, `DetourOutdoors`, …). Never substitute a journal photo or a generated fake of that venue.

Until a provider contract is reviewed, ship category covers only.

### 3. Private journal photos

**Now (this slice):** one optional photo per memory, device-only. `JournalPhotos` already re-encodes, strips metadata, stores under Application Support per user/memory, applies complete file protection, and excludes the files from backup. Recap and Memories read those local files. Account switch and deletion must not show or keep another user’s photos. The API has no image fields.

**Later, only after explicit opt-in upload:**

1. Keep the device copy as the source of truth until upload succeeds.
2. Upload a downsampled original (long edge ≤ 1440, metadata stripped), not the camera HEIC.
3. Derive a small thumbnail (about 320 px) on the server after sanitize; lists and recap grids load thumbnails only.
4. Serve both sizes from a **private** bucket through **short-lived signed URLs**. No public ACLs.
5. Cap the on-device decoded/image cache (count and bytes). Evict on memory warning, sign-out, and account switch.
6. Deletion is mandatory: memory delete, photo remove, and account delete enqueue object + thumbnail removal. Retry until gone. Do not keep venue-style copies of journal photos.

Do not upload journal photos in the local persona build, except when the user hangs one in a crew den (section 4). Do not use journal photos as Explore or quest art.

## What not to do

- Do not cache provider venue photos against their terms.
- Do not treat bundled covers as user memories.
- Do not add a cloud bucket, CDN, or signed-URL path in this slice.
- Do not store originals with GPS or camera metadata.

### 4. Den photos

A den photo is a copy the user explicitly shares with one crew, with a caption, from a finished quest. The private journal photo is untouched.

- The app re-encodes and strips metadata before upload; the server strips it again and accepts JPEG only.
- Only current crew members can read it, including people who join later. Outsiders get 404.
- The author or crew host can take it down. Leaving, blocking, or deleting the account removes that person's den photos.
- **Local build only:** bytes live in the `den_photos` table so deletion is atomic with membership. Before real users, move them to a private bucket with short-lived signed URLs and retried object deletion, as in section 3, and add moderation for reports.
