---
published: false
---

# Newsletter draft workflow

The maintainer reviews and sends newsletters personally. These tools generate local
review files and optionally duplicate the established Mailchimp campaign into an
**unsent draft**. They cannot send, schedule, or send test emails.

## Generate January copy

Use the intended send date, not just the issue month:

```bash
ruby tools/newsletter.rb --month 2027-01 --as-of 2027-01-15
```

January 15 is the provisional send date for the repurposed January issue; rebuild
when the actual send date is known. This writes `_drafts/2027-01-newsletter.md` and a
separate `_drafts/2027-01-newsletter-review.md`. No introduction, sponsor copy, announcements,
or invented editorial copy are added. Changing the intended send date requires
regenerating and reviewing the selection again.

The three calendar months start with `--month`. Events are grouped by start date
and sorted chronologically; an event that has ended before the effective date is
excluded. An ongoing event is eligible when its start month is in the window.
Empty months stay visible. Unknown dates are excluded and reported, never guessed.

Discounts and open CFPs cover all upcoming events. Promotional deadlines are checked
per status clause: `until` and `through` include the deadline date; `before` excludes
it. Expired claims are omitted. Missing years and ambiguous deadlines are withheld
for review. Registration is not inferred from an expired discount. This date check
is not a live availability check: verify the official source before using the draft.

List discounts by their earliest active offer deadline, soonest first. Offers
without an expiry date go last, ordered by conference start date. Break equal
deadline ties by conference start date, then name. CFP and general registration
deadlines do not determine discount order.

List open CFPs by their earliest closing deadline, soonest first, including a
mandatory abstract deadline when one is listed. Year-round calls and calls without
a deadline go last, ordered by conference start date, then name. Discount and
general registration deadlines do not determine CFP order.

Generation uses the later of the target month's first day and `--as-of`; without
`--as-of`, it uses the later of that month and today's date. Explicit dates make
repeat generation deterministic. Existing output files are replaced, including any
manual edits. Use `--output` and `--review-output` to preserve an edited draft.
Destinations must be inside `_drafts` or an existing operating-system temporary
directory; symlinks and files owned by another user are rejected.

## Preserve the original design and blocks

The reference is October 2026, newsletter #101, campaign `c58553fb90`. Its builder
content type is `multichannel`, with template identifier `13`. November's
HTML-upload campaign is not a template reference.

The block mapping in `tools/newsletter_blocks.rb` preserves these original regions:

| Block | Content |
| --- | --- |
| 7 | Sponsor copy: remove the block when there is no sponsor |
| 14 | Existing welcome line, with the issue number updated |
| 60, 61, 62 | First, second, and third calendar months |
| 26 | Upcoming discounts |
| 32 | Open CFPs |

All other blocks, surrounding layout, typography, links, social content, and footer
remain from the reference. The original highlights are **green background
`#00ff00` for Online** and **yellow background `#fefb41` for Free**. These are
background highlights, not replacement link/text colors. Deadline dates are bold.
Every listed event retains its linked name, location, dates, and supported status.

Given the original campaign HTML saved locally through a read-only API call:

```bash
ruby tools/newsletter_blocks.rb --month 2027-01 --as-of 2027-01-15 --issue 103 --template /path/to/original-101.html
```

The command creates Markdown, plain text, block-copy JSON, a local HTML preview,
and a separate review report in `_drafts`. `--output-prefix` can redirect these
files to an allowed directory. The renderer refuses an unexpected template rather
than designing a replacement.

**The HTML file is a review preview. Never upload it as campaign content.**
Replacing campaign content with raw HTML loses the newer builder's editable blocks
and routes the campaign through the Legacy builder. The local plain-text file is a
copy review aid; also inspect Mailchimp's final plain-text version after block edits.

## Existing Mailchimp draft and original copy procedure

The January issue reuses the existing unsent December campaign `cf0d58d8de` and
keeps issue #103. Its historical receipt remains
`_drafts/2026-12-mailchimp-receipt.json`. Do not replicate another campaign or reset
the receipt to repurpose it. The command below documents the original template-copy
step, not a January creation step. Its saved settings still use the old December
title; the strict client rejects different settings against that receipt. Rename
the existing campaign and edit its blocks in the Mailchimp editor when accessible,
then verify its unsent state. Local January file names do not change Mailchimp.

Keep `MAILCHIMP_API_KEY` in the environment or the existing Git-ignored `.env`.
Never pass a key on the command line, print it, or commit it.

```bash
ruby tools/mailchimp_draft.rb --source c58553fb90 --title "December 26 Edition - Upcoming Conferences Newsletter #103 (DRAFT - BLOCKS PENDING)" --subject "Upcoming Testing Conferences" --preview "Quickly find events, discounts and speaking opportunities" --receipt _drafts/2026-12-mailchimp-receipt.json
```

The client duplicates the reference and changes only the copy's title, subject,
and preview text. It verifies the copy remains unsent and retains the builder and
template. It deliberately does not upload content. Its request allowlist rejects
send, schedule, test-send, content uploads, recipient changes, and arbitrary API
operations. The API key itself is not restricted by this local client; do not use
an unrestricted helper or grant an agent access to credentials for delivery work.

A receipt records the copy's identifier and progress. Reuse that receipt on retries.
If replication has an unknown result, the client stops instead of creating another
copy: identify the existing draft before retrying. Never delete the receipt just
to bypass this protection.

Mailchimp's public content API exposes HTML and legacy editable template regions,
not this newer builder's document blocks. After replication, the copied campaign
still contains the previous issue. It is **incomplete**, and its title says so.
Update the mapped blocks in the existing Mailchimp editor, remove sponsor block 7,
and preserve all other blocks. Use the generated block copy and local preview as
references. Browser editing requires authorization when the user requested API-only
work; do not switch methods silently.

## Handoff for your review and send

1. Verify the intended send date and every event's official details and availability.
2. Review each changed block, color highlight, link, and date; confirm no completed
   events, old sponsor copy, or unapproved introduction remains.
3. Check desktop and mobile previews and Mailchimp's final plain-text version.
4. Confirm the original builder and editable blocks remain, and the campaign is an
   unsent draft with no scheduled time and zero sent emails.
5. You send a test message, review the result, choose recipients, and send or schedule
   the campaign yourself. The tools and agent stop before any delivery action.

## Checks

```bash
ruby test/newsletter_test.rb
ruby test/newsletter_blocks_test.rb
ruby test/mailchimp_draft_test.rb
ruby tools/validate_data.rb
ruby test/validate_data_test.rb
```

When the installed dependencies support it, also run the repository's Jekyll and
htmlproofer checks. Do not edit generated `_site` output to work around build failures.
