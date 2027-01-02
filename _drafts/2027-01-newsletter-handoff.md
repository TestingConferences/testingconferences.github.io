# January 2027 newsletter draft — issue #103

The unsent December edition is repurposed as January's newsletter. Prepared
January 1, 2027, with **January 15 as a provisional send date**. Nothing was sent,
test-sent, scheduled, or published. The actual send date is still the maintainer's
choice; rebuild and recheck when it is known.

## Review files

- [Read January's newsletter](2027-01-newsletter.md).
- [Existing-design preview](2027-01-newsletter-preview.html).
- [Plain-text copy](2027-01-newsletter.txt).
- [Editable block copy](2027-01-newsletter-blocks.json).
- [Sources, exclusions, and review gaps](2027-01-newsletter-review.md).
- [Source corrections and January-specific selections](2027-01-newsletter-adjustments.json).

The calendar covers January–March 2027: 19 events (four January, four February,
eleven March), 14 discounts, and 18 CFP listings (15 distinct calls). Discount and
CFP sections retain the approved deadline ordering; undated offers and year-round
or undated calls appear last in conference-date order.

Suggested subject: **Your testing conference calendar: January–March 2027**.
Suggested preheader: **14 upcoming discounts and 18 CFP listings, plus a three-month
conference calendar.**

## Mid-January selection and carryover

Retain issue #103 because the December edition was never sent. Valid event data
and offers carry over into the January issue. No separate authored December intro,
announcement, sponsor, or recap was present in the old draft. The review notes
identify an existing December article as an optional editorial link; it was not
added to newsletter copy. Completed December events remain excluded.

The provisional January 15 cutoff removes the early-January Software Quality
Experience Days, ISSTA, and SQA Days CFPs. Austin's obsolete super early bird is
replaced with the organizer's published January 4–February 3 early-bird tier.
That schedule was checked January 1; its future availability still needs review.
Most other source checks date from December 31; HUSTEF's CFP was last verified
December 28 because the later recheck was blocked.

**Time-sensitive before sending:** QA&TEST Safety's CFP closes January 15; Agile
Testing Days' 40% offer ends January 16. Verify these against the exact send date
and organizer timezone. Later sends require regeneration, not just a title change.

Unverified Istanbul and Live2Test promotions remain withheld. Earlier verified
source corrections, including Delhi naming, registration labels, and CFP deadline
labels, remain in `_data/current.yml`.

## Repurpose the existing Mailchimp campaign

This session did not access or update Mailchimp. Keep the existing campaign
`cf0d58d8de` (web ID `6431621`); do not create another copy. Its recorded old title
is December 26 Edition - Upcoming Conferences Newsletter #103 (DRAFT - BLOCKS
PENDING). The prior handoff says it contains October content; its current content
and delivery status remain unverified.

Proposed replacement internal title: **January 2027 Edition - Upcoming Conferences
Newsletter #103 (DRAFT - BLOCKS PENDING)**. This is a local target, not an assertion
that Mailchimp has been renamed.

The historical [December receipt](2026-12-mailchimp-receipt.json) is unchanged.
Do not edit or reset it to bypass the client's settings comparison, or create a
new receipt to trigger replication. Renaming local files does not rename a campaign.
Use the existing Mailchimp editor to update the campaign title and editable blocks
when access is available, then verify the actual unsent state.

Remove sponsor block 7, retain welcome issue #103 in block 14, put January, February,
and March into blocks 60, 61, and 62, and replace discount/CFP blocks 26/32.
Update the subject and preheader. Preserve all other layout, links, and footer
content. Reference: October #101, source `c58553fb90`, builder `multichannel`,
template `13`. **Never upload preview HTML as campaign content.**

## Validation and final review

Local checks cover issue/month metadata, January 15 filtering, approved ordering,
block/preview agreement, unchanged surrounding template, tracking links, green
Online/yellow Free highlights, and sponsor removal. The existing suite passes 76 tests / 342 assertions; data validation passes with
96 existing warnings. These checks cover selection and ordering behavior. No generator behavior was changed for this issue
repurpose. Jekyll/htmlproofer remain unavailable without missing project gems.
Actual Mailchimp desktop/mobile and final plain-text review remain pending; the
previous preview had inherited mobile overflow.

Before delivery, the maintainer reviews the exact final content and availability,
then confirms status `save`, zero sent emails, no send time, and the original
editable builder/template. Only the maintainer performs test sends or delivery.
