# December newsletter draft — January–March 2027 calendar

Prepared December 31, 2026. The December issue remains newsletter #103, with its
calendar shifted to **January, February, and March 2027**. Nothing was sent,
test-sent, scheduled, or published.

## Review files

- [Newsletter copy](2026-12-newsletter.md): 19 events — four January, four February,
  eleven March — plus 14 discounts and 21 CFP listings (18 distinct calls).
- [Existing-design preview](2026-12-newsletter-preview.html).
- [Plain-text copy](2026-12-newsletter.txt).
- [Editable block copy](2026-12-newsletter-blocks.json).
- [Source checks and remaining gaps](2026-12-newsletter-review.md).
- [Source corrections and newsletter-only exclusions](2026-12-newsletter-adjustments.json).

Suggested subject: **Your testing conference calendar: January–March 2027**.
Suggested preheader: **14 upcoming discounts and 21 CFP listings, plus a three-month
conference calendar.** Discounts run from the soonest expiry to the latest;
offers without an expiry date come last, ordered by conference date. CFPs use the
same closing-deadline order, with year-round and undated calls last. No introduction, announcement, or sponsor copy was added.

Calendar status checks were completed December 31 against official sources. The
expiry filter uses January 1, the start of the calendar window; this does not claim
a live January 1 source check. TAPOST, EuroSTAR, Test Coast, and Nordic CFP offers
ending December 31 are omitted. No replacement send date has been scheduled. If
preparing for a later send date, rebuild against that date and check availability.

## Status corrections

Verified corrections are saved in `_data/current.yml` as well as the draft:
StackConnect Noida becomes Delhi/New Delhi; unsupported free-admission claims are
removed from its three listings; Testing Peers uses general open registration;
ISSTA distinguishes mandatory abstracts and full papers; TestingMind calls are
labelled as a year-round series call; TestCon uses the current 2027 CFP source and
omits an ambiguous discount deadline; Agile Testing Days limits its 40% offer to
in-person passes. MoTaCon dates include the workshop day. TestIstanbul’s expired
December 23 discount is removed while its verified CFP remains.

PNSQC Quality Jam's free/open status is restored in the newsletter after the
organizer homepage confirmed it. German Testing Day's verified early-bird offer is
included, using the main event dates. Unverified Istanbul and Live2Test promotions
remain withheld. HUSTEF's CFP was last verified December 28 because today's recheck
was blocked. Details and source links are outside newsletter copy in the review file.

## Mailchimp still needs these blocks

This refresh did not access or update Mailchimp. The prior receipt identifies
campaign `cf0d58d8de` (web ID `6431621`), titled December 26 Edition - Upcoming
Conferences Newsletter #103 (DRAFT - BLOCKS PENDING). Its previous handoff says it
contains October content. Current content and delivery status remain unverified.
The existing receipt is preserved; no duplicate was created.

Use the existing editable builder to remove sponsor block 7, update welcome block
14, put January/February/March into blocks 60/61/62, replace discount/CFP blocks
26/32, and set the proposed subject and preheader. Preserve all other layout, links,
and footer content. Reference: October #101, campaign `c58553fb90`, builder
`multichannel`, template `13`. **Never upload the preview HTML as campaign content.**

Local structural checks cover the block mapping, unchanged surrounding template,
tracking links, green Online/yellow Free highlights, and sponsor removal. The
preview is about 81 KB. Actual Mailchimp desktop/mobile and plain-text review remain
pending; the previous preview had inherited mobile overflow. Jekyll/htmlproofer
cannot run without the missing project gems. Existing newsletter, block, client,
and validator tests pass (76 tests, 342 assertions); newsletter tests require an isolated
copy outside `/tmp` because one test assumes the checkout is not an allowed
system temporary output directory.

Before any delivery, the maintainer reviews final content and live availability,
then confirms status `save`, zero sent emails, no send time, and the original
editable builder/template. Only the maintainer performs test sends or delivery.
