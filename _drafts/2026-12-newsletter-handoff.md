# December 2026 newsletter draft

Prepared for an intended send date of **December 30, 2026**, using the current
conference catalog and official source checks performed December 28. Nothing was
sent, test-sent, scheduled, or published.

## Local draft ready for review

- [Read the copy](2026-12-newsletter.md): four January events, four February events,
  15 discounts, and 22 CFP listings. Completed December events are excluded.
- [Preview the existing design](2026-12-newsletter-preview.html).
- [Plain-text copy](2026-12-newsletter.txt).
- [Replacement block copy](2026-12-newsletter-blocks.json): issue #103; calendar,
  discount, CFP, and welcome blocks only; sponsor block 7 must be removed.
- [Review notes and sources](2026-12-newsletter-review.md).
- [Documented catalog adjustments](2026-12-newsletter-adjustments.json).

Suggested subject: **Your testing conference calendar: January–February 2027**.
Suggested preheader: **15 upcoming discounts and 22 CFP listings, plus a three-month
conference calendar.** No introduction, announcement, or sponsor copy was added.

The draft corrects StackConnect Noida to the official Delhi edition, removes
unverified free-admission claims, distinguishes ISSTA's mandatory abstract and
full-paper deadlines, and includes the confirmed Agile Testing Days 40% offer for
in-person passes. Ambiguous or unverified promotions are withheld in the review
notes. Newsletter adjustments do not change the website's conference catalog.

## Mailchimp content still needs updating

The previous receipt identifies campaign `cf0d58d8de`, web ID `6431621`, titled
December 26 Edition - Upcoming Conferences Newsletter #103 (DRAFT - BLOCKS PENDING).
The previous handoff reports that it still contains October's content and sponsor.
**This session could not inspect or update that campaign:** no local API credential
or usable browser session was available. Its current status has not been reverified.
The receipt was preserved, and no duplicate campaign was created.

Use the existing editable builder to remove sponsor block 7, update welcome block
14, replace month blocks 60–62 and discount/CFP blocks 26/32, and set the proposed
subject and preheader. Preserve all other layout, links, and footer content.
The reference remains October #101 (`c58553fb90`), builder `multichannel`, template
`13`. **Never upload the preview HTML as campaign content.**

## Checks and remaining review

The local preview retains the previous preview's containers, CSS, footer, and
unmapped blocks, with green Online and yellow Free background highlights. It is
about 76 KB. Structural checks confirm the mapped replacement content and absence
of the sponsor row. Desktop and mobile rendering have not been rechecked in this
session; the previous handoff noted inherited mobile overflow.

Newsletter tests pass: 39 tests / 180 assertions, using an isolated copy outside
`/tmp`. Running them directly in this worktree first produced one path-assumption
failure because `/tmp` is an explicitly allowed output directory. Block tests pass
(6 / 59); draft-only Mailchimp client tests pass (10 / 56); validator tests pass
(17 / 39). Data validation passes with 97 existing warnings. Jekyll and htmlproofer
could not run because the required gems are not installed.

Before sending, recheck live availability for December 30, review the final
Mailchimp desktop/mobile previews and plain text, and verify status `save`, zero
sent emails, no send time, and the original editable builder/template. Only the
maintainer sends tests, chooses recipients, or sends/schedules the newsletter.

If the intended send date changes, rebuild the selection and reapply the documented
source adjustments. Regeneration replaces manual edits; preserve this review copy.
