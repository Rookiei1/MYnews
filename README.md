# MYnews • iPhone • 1.0 (1)

Use Xcode 26 or newer with an iOS simulator and XcodeGen. From this directory run:

    brew install xcodegen
    xcodegen generate
    open MYnews.xcodeproj

Choose MYnews and an iPhone simulator. Run tests with Command-U. The included GitHub workflow only runs simulator checks. For a device build select an authorized signing team. Proposed bundle ID com.rookiei1.mynews. Verify registration and app name availability before distribution.

## Acceptance checks
- Add a public HTTPS web page advertising an RSS or Atom link, then try a direct XML URL. Confirm a duplicate feed adds no second subscription.
- Pull to refresh, filter by publication, search, open a story, switch to Unread, save one and reopen offline. Check saved excerpts survive source removal.
- Test light and dark appearance, large text, offline refresh, and an unsupported site. Check background app refresh on a physical device. iOS schedules the actual run.
- The feed provides excerpts. The publisher serves the article and may require login. No paywall bypass. Up to 80 entries per fetch and 1200 recent unsaved items. Missing dates fall back to fetch time.

## Store preparation
Proposed name MYnews · Subtitle Your personal daily paper
English description: Choose the publications you follow and read their latest headlines in a quiet, black-and-white newspaper layout. Add a website with a discoverable RSS or Atom feed, search recent excerpts, and keep stories for later. Open the original story in the publisher’s own words.

Before submission verify source permissions, privacy disclosures and support URL, real device screenshots, age rating, distribution territories (exclude mainland China), price and signing. No release has been made.
