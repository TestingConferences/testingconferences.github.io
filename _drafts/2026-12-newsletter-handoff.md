# December 2026 newsletter handoff

**No emails were sent, test-sent, or scheduled during this preparation.**

## Mailchimp draft: template copied, content incomplete

- Campaign: `cf0d58d8de` (Mailchimp web ID `6431621`).
- Title: December 26 Edition - Upcoming Conferences Newsletter #103 (DRAFT - BLOCKS PENDING).
- Verified status: `save`; zero emails sent; no send time.
- Original reference: October issue #101, campaign `c58553fb90`.
- Preserved builder content type: `multichannel`; template ID: `13`.
- All 51 original block markers and all original text-block contents were retained.

**The Mailchimp copy still contains October's content and sponsor copy. It is not
ready to send.** The public API does not expose the new builder's document blocks.
A browser-editor step is pending the user's answer about editor access; no raw HTML
was uploaded. Delete sponsor block 7, update welcome block 14, replace month blocks
60–62 and discount/CFP blocks 26/32 using the generated block copy. Then inspect the
actual Mailchimp draft and its plain-text version.

## Local December copy ready for review

- `2026-12-newsletter-preview.html`: existing design with proposed block changes.
- `2026-12-newsletter-blocks.json`: block IDs and replacement rich-text HTML.
- `2026-12-newsletter.md` and `.txt`: readable content review copies.
- `2026-12-newsletter-review.md`: selections, sources, and withheld claims.

Selection uses December 1, 2026 as the intended send date. December has three listed
events; January has one; February has none. Completed November events are excluded.
The expired Living Documentation discount and Test Coast CFP are withheld. No new
introduction, announcement, sponsor copy, or recap was written. If sending on another
date, regenerate and review again before updating the campaign.

The local preview preserves the original template's CSS and block containers.
Desktop has no horizontal overflow at 660px. The local 375px preview has horizontal
overflow (552px); the unmodified October HTML also overflows (696px). This inherited
layout issue requires review in Mailchimp's actual mobile preview; it is not marked
passed and no template redesign was applied silently. Remote assets may also be
unavailable in local previews.

## Maintainer-controlled delivery

Review the final blocks, source facts, links, dates, desktop/mobile rendering, and
plain text. Confirm the newer builder remains intact and the campaign is unsent.
Only the maintainer sends test copies or performs the final send/schedule action.
