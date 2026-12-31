#!/usr/bin/env ruby
# frozen_string_literal: true

require 'date'
require 'minitest/autorun'
require 'stringio'
require 'tmpdir'
require_relative '../tools/newsletter'

class NewsletterTest < Minitest::Test
  FIXTURE = File.expand_path('fixtures/newsletter/current.yml', __dir__)

  def test_effective_date_excludes_completed_events_but_keeps_events_ending_today
    event = event_with(name: 'November Event')
    assert_empty Newsletter.group_for_window([event], Date.new(2026, 11, 1), as_of: Date.new(2026, 11, 19)).values.flatten
    assert_equal [event], Newsletter.group_for_window([event], Date.new(2026, 11, 1), as_of: Date.new(2026, 11, 18)).values.flatten
  end

  def test_expired_promotions_are_filtered_independently_without_inventing_registration
    status = '<a href="https://example.com/early">Early Bird Registration is Open</a> until November 17, 2026 | CFP is Open through November 18, 2026 | Registration is Open'
    event = event_with(name: 'Mixed Offers', status: status)
    date = Date.new(2026, 11, 18)
    assert_empty Newsletter.upcoming_discounts([event], Date.new(2026, 11, 1), as_of: date)
    assert_equal [event], Newsletter.open_cfps([event], Date.new(2026, 11, 1), as_of: date)
    assert_equal 'CFP is Open through November 18, 2026 | Registration is Open', Newsletter.filtered_status(status, as_of: date)
    assert_equal '', Newsletter.filtered_status('Early Bird Registration is Open until November 17, 2026', as_of: date)
  end

  def test_deadline_boundaries_missing_year_and_ambiguous_deadlines
    date = Date.new(2026, 11, 18)
    assert_equal '', Newsletter.filtered_status('CFP is Open before November 18, 2026', as_of: date)
    assert_equal 'CFP is Open until November 18, 2026', Newsletter.filtered_status('CFP is Open until November 18, 2026', as_of: date)
    assert_equal '', Newsletter.filtered_status('CFP is Open until November 17', as_of: date)
    event = event_with(name: 'Ambiguous', status: 'Early Bird Registration is Open until next week | Registration is Open')
    catalog = Newsletter::Catalog.new(events: [event], unparseable: [])
    assert_equal 'Registration is Open', Newsletter.filtered_status(event.status, as_of: date)
    assert_includes Newsletter.render_review(catalog, Date.new(2026, 11, 1), as_of: date), 'next week'
  end

  def test_presale_is_selected_and_iso_as_of_is_validated
    event = event_with(name: 'Presale', status: 'Presale tickets are available through November 18, 2026')
    assert_equal [event], Newsletter.upcoming_discounts([event], Date.new(2026, 11, 1), as_of: Date.new(2026, 11, 18))
    assert_raises(Newsletter::InputError) { Newsletter.parse_as_of('2026-02-30') }
    assert_raises(Newsletter::InputError) { Newsletter.parse_as_of('2026-2-03') }
  end

  def test_filter_preserves_active_links_without_changing_source
    source = '<a href="https://example.com/cfp?a=1&amp;b=2">CFP is Open</a> through November 18, 2026 | Early Bird Registration is Open until November 17, 2026'
    original = source.dup
    filtered = Newsletter.filtered_status(source, as_of: Date.new(2026, 11, 18))
    assert_equal '<a href="https://example.com/cfp?a=1&amp;b=2">CFP is Open</a> through November 18, 2026', filtered
    assert_equal original, source
  end

  def test_review_lists_selections_and_distinguishes_expired_ambiguous_and_completed_exclusions
    active = event_with(name: 'Selected', status: 'CFP is Open until November 17, 2026 | Early Bird Registration is Open until next week')
    completed = event_with(name: 'Completed')
    completed.end_date = Date.new(2026, 11, 17)
    undated = event_with(name: 'Undated')
    undated.source['dates'] = '2027 TBA'
    catalog = Newsletter::Catalog.new(events: [active, completed], unparseable: [undated])
    report = Newsletter.render_review(catalog, Date.new(2026, 11, 1), as_of: Date.new(2026, 11, 18))
    assert_includes report, 'as of 2026-11-18'
    assert_includes report, '## Selected conferences'
    assert_includes report, '### November 2026 (1)'
    assert_includes report, '[Selected](<https://example.com/event>)'
    assert_includes report, '## Expired promotions withheld'
    assert_includes report, 'CFP is Open until November 17, 2026'
    assert_includes report, '## Ambiguous promotion deadlines'
    assert_includes report, 'Early Bird Registration is Open until next week'
    assert_includes report, '## Completed events excluded'
    assert_includes report, '[Completed](<https://example.com/event>)'
    assert_includes report, 'Undated'
    assert_includes report, 'does not verify live availability'
    assert_includes report, 'manual provider review, testing and sending'
  end

  def test_registration_invite_and_ticket_deadlines_do_not_leave_stale_claims
    date = Date.new(2026, 12, 1)
    assert_equal '', Newsletter.filtered_status('Registration is Open until November 30, 2026', as_of: date)
    assert_equal '', Newsletter.filtered_status('Request Your Free Invite; invites close on November 30, 2026', as_of: date)
    assert_equal '', Newsletter.filtered_status('Tickets are available through November 30', as_of: date)
    assert_equal 'Registration is Open closes on December 1, 2026', Newsletter.filtered_status('Registration is Open closes on December 1, 2026', as_of: date)
    assert_equal 'Registration is Open', Newsletter.filtered_status('Tickets are available until November 30, 2026 | Registration is Open', as_of: date)
  end

  def test_cli_effective_date_is_used_and_review_is_a_separate_file
    Dir.mktmpdir do |directory|
      output = File.join(directory, 'newsletter.md')
      stderr = StringIO.new
      result = Newsletter.run(['--month', '2026-11', '--as-of', '2026-12-01', '--output', output],
                              data_file: FIXTURE, stdout: StringIO.new, stderr: stderr)
      assert_equal 0, result, stderr.string
      draft = File.read(output)
      refute_includes draft, 'Alpha November Conference'
      assert_includes draft, 'December Conference'
      refute_includes draft, 'Missing Date Conference'
      report = File.read(File.join(directory, 'newsletter-review.md'))
      assert_includes report, 'as of 2026-12-01'
      assert_includes report, 'Missing Date Conference'
    end
  end

  def test_cli_default_effective_date_cannot_precede_target_month
    Dir.mktmpdir do |directory|
      output = File.join(directory, 'newsletter.md')
      Date.stub(:today, Date.new(2026, 10, 1)) do
        assert_equal 0, Newsletter.run(['--month', '2026-11', '--output', output],
                                      data_file: FIXTURE, stdout: StringIO.new, stderr: StringIO.new)
      end
      assert_includes File.read(File.join(directory, 'newsletter-review.md')), 'as of 2026-11-01'
      Date.stub(:today, Date.new(2026, 12, 1)) do
        assert_equal 0, Newsletter.run(['--month', '2026-11', '--output', output],
                                      data_file: FIXTURE, stdout: StringIO.new, stderr: StringIO.new)
      end
      refute_includes File.read(output), 'Alpha November Conference'
    end
  end

  def test_target_month_requires_exact_year_month_format
    error = assert_raises(Newsletter::InputError) do
      Newsletter.parse_target_month('2026-1')
    end

    assert_equal 'Month must use YYYY-MM format: 2026-1', error.message
  end

  def test_target_month_rejects_an_invalid_calendar_month
    error = assert_raises(Newsletter::InputError) do
      Newsletter.parse_target_month('2026-13')
    end

    assert_equal 'Month is not valid: 2026-13', error.message
  end

  def test_target_month_returns_the_first_day
    assert_equal Date.new(2026, 11, 1), Newsletter.parse_target_month('2026-11')
  end

  def test_parses_supported_event_date_formats
    cases = {
      'November 18, 2026' => [Date.new(2026, 11, 18), Date.new(2026, 11, 18)],
      'November 4-6, 2026' => [Date.new(2026, 11, 4), Date.new(2026, 11, 6)],
      'November 30 - December 2, 2026' => [Date.new(2026, 11, 30), Date.new(2026, 12, 2)],
      'March 4-5 March, 2027' => [Date.new(2027, 3, 4), Date.new(2027, 3, 5)],
      'Sept 8-9, 2027' => [Date.new(2027, 9, 8), Date.new(2027, 9, 9)]
    }

    cases.each do |source, expected|
      range = Newsletter.parse_date_range(source)

      refute_nil range, "expected #{source.inspect} to parse"
      assert_equal expected[0], range.start_date, source
      assert_equal expected[1], range.end_date, source
    end
  end

  def test_unparseable_or_ambiguous_dates_are_not_guessed
    assert_nil Newsletter.parse_date_range('2027 TBA')
    assert_nil Newsletter.parse_date_range('Sometime next spring')
    assert_nil Newsletter.parse_date_range(nil)
  end

  def test_rejects_reversed_ranges_and_only_rolls_over_at_a_clear_year_boundary
    assert_nil Newsletter.parse_date_range('November 19-16, 2026')
    assert_nil Newsletter.parse_date_range('November 30 - October 2, 2026')
    assert_nil Newsletter.parse_date_range('December 30 - February 2, 2027')

    range = Newsletter.parse_date_range('December 30 - January 2, 2027')

    refute_nil range
    assert_equal Date.new(2026, 12, 30), range.start_date
    assert_equal Date.new(2027, 1, 2), range.end_date
  end

  def test_catalog_keeps_unparseable_events_for_editorial_review
    catalog = Newsletter.load_catalog(FIXTURE)

    assert_equal 14, catalog.events.length
    assert_equal [
      'Date To Be Announced Conference',
      'Missing Date Conference'
    ], catalog.unparseable.map(&:name)
  end

  def test_three_month_window_crosses_year_and_orders_events
    catalog = Newsletter.load_catalog(FIXTURE)
    target_month = Newsletter.parse_target_month('2026-11')

    groups = Newsletter.group_for_window(catalog.events, target_month)

    assert_equal [Date.new(2026, 11, 1), Date.new(2026, 12, 1), Date.new(2027, 1, 1)], groups.keys
    assert_equal [
      'Alpha November Conference',
      'Beta November Conference',
      'Cross-Month Conference'
    ], groups.fetch(Date.new(2026, 11, 1)).map(&:name)
    assert_equal ['December Conference'], groups.fetch(Date.new(2026, 12, 1)).map(&:name)
    assert_equal ['January Conference'], groups.fetch(Date.new(2027, 1, 1)).map(&:name)
  end

  def test_cross_month_event_is_grouped_under_its_start_month
    catalog = Newsletter.load_catalog(FIXTURE)
    groups = Newsletter.group_for_window(catalog.events, Date.new(2026, 12, 1))

    refute_includes groups.fetch(Date.new(2026, 12, 1)).map(&:name), 'Cross-Month Conference'
  end

  def test_converts_supported_status_html_to_safe_markdown
    source = <<~HTML.strip
      <a href="https://example.com/tickets?utm_source=testingconferences&amp;plan=early">Early Bird **Registration** &amp; Pricing</a> until December 1, 2026 | <strong>Save 20%</strong><script>alert(1)</script>
    HTML

    converted = Newsletter.status_markdown(source)

    assert_equal(
      '[Early Bird \*\*Registration\*\* &amp; Pricing](<https://example.com/tickets?utm_source=testingconferences&plan=early>) until December 1, 2026 | Save 20%',
      converted
    )
    assert_equal 'Review details', Newsletter.status_markdown('<a href="javascript:alert(1)">Review details</a>')
  end

  def test_markdown_links_preserve_parentheses_in_destinations
    status = Newsletter.status_markdown(
      '<a href="https://example.com/tickets)preview">Registration is Open</a>'
    )
    event = event_with(
      name: 'Parenthesized URL Conference',
      url: 'https://example.com/event)preview'
    )
    draft = Newsletter.render(Newsletter::Catalog.new(events: [event], unparseable: []), Date.new(2026, 11, 1))

    assert_equal '[Registration is Open](<https://example.com/tickets)preview>)', status
    assert_includes draft, '### [Parenthesized URL Conference](<https://example.com/event)preview>)'
  end

  def test_escapes_markdown_significant_source_text
    assert_equal(
      'QA &lt;script&gt;alert(1)&lt;/script&gt; &amp; \\[Lab\\] \\*Conference\\* \\#1',
      Newsletter.escape_markdown('QA <script>alert(1)</script> & [Lab] *Conference* #1')
    )
  end

  def test_selects_all_upcoming_active_discounts_outside_event_window
    catalog = Newsletter.load_catalog(FIXTURE)

    discounts = Newsletter.upcoming_discounts(catalog.events, Date.new(2026, 11, 1))

    assert_equal [
      'Early Bird Conference',
      'Blind Ticket Conference',
      'Blind Registration Conference'
    ], discounts.map(&:name)
  end

  def test_discounts_sort_by_expiry_then_put_undated_offers_in_event_date_order
    events = [
      event_with(name: 'Undated Later', dates: 'March 4, 2027', status: 'Early Bird Registration is Open'),
      event_with(name: 'Later Deadline', dates: 'January 10, 2027', status: 'Early Bird Registration is Open until December 20, 2026'),
      event_with(name: 'Undated Sooner', dates: 'January 5, 2027', status: 'Discount is available'),
      event_with(name: 'Soonest Deadline', dates: 'May 1, 2027', status: 'Early Bird Registration is Open until November 20, 2026'),
      event_with(name: 'Same Deadline Later Event', dates: 'April 5, 2027', status: 'Early Bird Registration is Open before December 1, 2026'),
      event_with(name: 'ISO Deadline', dates: 'March 1, 2027', status: 'Presale tickets are available through 2026-11-25'),
      event_with(name: 'Same Deadline Earlier Event', dates: 'February 5, 2027', status: 'Early Bird Registration is Open through December 1, 2026')
    ]

    discounts = Newsletter.upcoming_discounts(events, Date.new(2026, 11, 1))

    assert_equal [
      'Soonest Deadline', 'ISO Deadline', 'Same Deadline Earlier Event',
      'Same Deadline Later Event', 'Later Deadline', 'Undated Sooner', 'Undated Later'
    ], discounts.map(&:name)
  end

  def test_discount_order_uses_only_active_discount_deadlines
    events = [
      event_with(name: 'Other Deadlines', status: 'CFP is Open until November 2, 2026 | Registration is Open until November 3, 2026 | Early Bird Registration is Open until December 15, 2026'),
      event_with(name: 'Closed Offer Ignored', status: 'Early Bird Registration is Closed until November 2, 2026 | Discount is available until December 10, 2026'),
      event_with(name: 'Expired Offer Ignored', status: 'Early Bird Registration is Open until October 31, 2026 | Discount is available until November 30, 2026'),
      event_with(name: 'Multiple Offers', status: 'Early Bird Registration is Open until December 12, 2026 | Discount is available until November 20, 2026'),
      event_with(name: 'Repeated Offers', status: 'Early Bird Registration is Open until December 12, 2026; Early Bird Registration is Open until November 15, 2026'),
      event_with(name: 'Undated With CFP', status: 'Discount is available | CFP is Open until November 1, 2026')
    ]

    discounts = Newsletter.upcoming_discounts(events, Date.new(2026, 11, 1))

    assert_equal [
      'Repeated Offers', 'Multiple Offers', 'Expired Offer Ignored',
      'Closed Offer Ignored', 'Other Deadlines', 'Undated With CFP'
    ], discounts.map(&:name)
    assert_empty Newsletter.upcoming_discounts([events[4]], Date.new(2026, 11, 1), as_of: Date.new(2026, 11, 16))
  end

  def test_discount_state_is_evaluated_in_the_discount_clause
    events = [
      event_with(
        name: 'Closed Early Bird',
        status: 'Early Bird Registration is Closed | Regular Registration is Open'
      ),
      event_with(
        name: 'Closed Inline Early Bird',
        status: 'Early Bird Registration is Closed, regular registration is open'
      ),
      event_with(
        name: 'Closed Reverse Early Bird',
        status: 'Regular Registration is Open, Early Bird Registration is Closed'
      ),
      event_with(
        name: 'Open Early Bird',
        status: 'Early Bird Registration is Open | CFP is Closed'
      ),
      event_with(
        name: 'Open Early Bird First',
        status: 'Early Bird Registration is Open, CFP is Closed'
      ),
      event_with(
        name: 'Open Early Bird Last',
        status: 'CFP is Closed, Early Bird Registration is Open'
      ),
      event_with(
        name: 'Open Early Bird After Closed Registration',
        status: 'Regular Registration is Closed, Early Bird Registration is Open'
      ),
      event_with(
        name: 'Open Early Bird After Conjunction',
        status: 'Early bird registration is open, and the CFP is closed'
      ),
      event_with(
        name: 'Dated Early Bird',
        status: 'Early Bird Registration until December 1, 2026'
      )
    ]

    discounts = Newsletter.upcoming_discounts(events, Date.new(2026, 11, 1))

    assert_equal [
      'Dated Early Bird',
      'Open Early Bird',
      'Open Early Bird After Closed Registration',
      'Open Early Bird After Conjunction',
      'Open Early Bird First',
      'Open Early Bird Last'
    ], discounts.map(&:name)
  end

  def test_comma_only_splits_when_it_introduces_another_status_subject
    events = [
      event_with(name: 'Sold Out Discount', status: 'Early bird discount, sold out'),
      event_with(
        name: 'Expired Repeated Discount',
        status: 'Early bird discount, but the discount has expired'
      ),
      event_with(
        name: 'Expired Repeated Registration',
        status: 'Early bird registration is open, but the registration has expired'
      ),
      event_with(
        name: 'Expired Repeated Named Discount',
        status: 'Early bird discount is open, but the early bird discount has expired'
      ),
      event_with(
        name: 'Available Registration',
        status: 'Early bird registration, available through January 1'
      )
    ]

    discounts = Newsletter.upcoming_discounts(events, Date.new(2026, 11, 1))

    assert_empty discounts
  end

  def test_selects_all_upcoming_open_cfps_outside_event_window
    catalog = Newsletter.load_catalog(FIXTURE)

    cfps = Newsletter.open_cfps(catalog.events, Date.new(2026, 11, 1))

    assert_equal [
      'Open CFP Conference',
      'Alternate Open Call for Papers Conference'
    ], cfps.map(&:name)
  end

  def test_cfps_sort_by_closing_deadline_then_year_round_and_undated_event_dates
    events = [
      event_with(name: 'Undated Later', dates: 'June 1, 2027', status: 'CFP is Open'),
      event_with(name: 'Later Deadline', dates: 'January 10, 2027', status: 'CFP is Open until December 20, 2026'),
      event_with(name: 'Year-round Call', dates: 'January 5, 2027', status: 'Early Bird Registration is Open until November 3, 2026 | Year-round CFP is Open'),
      event_with(name: 'Soonest Deadline', dates: 'August 1, 2027', status: 'CFP is Open until November 20, 2026'),
      event_with(name: 'Same Deadline Later Event', dates: 'April 5, 2027', status: 'CFP is Open before December 1, 2026'),
      event_with(name: 'ISO Deadline', dates: 'March 1, 2027', status: 'Call for Papers is Open through 2026-11-25'),
      event_with(name: 'Same Deadline Earlier Event', dates: 'February 5, 2027', status: 'CFP is Open through December 1, 2026'),
      event_with(name: 'Undated Sooner', dates: 'January 2, 2027', status: 'CFP is Open')
    ]

    cfps = Newsletter.open_cfps(events, Date.new(2026, 11, 1))

    assert_equal [
      'Soonest Deadline', 'ISO Deadline', 'Same Deadline Earlier Event',
      'Same Deadline Later Event', 'Later Deadline', 'Undated Sooner', 'Year-round Call', 'Undated Later'
    ], cfps.map(&:name)
  end

  def test_cfp_order_uses_only_open_call_deadlines_and_mandatory_abstract_dates
    events = [
      event_with(name: 'Discount Deadline Ignored', status: 'Early Bird Registration is Open until November 2, 2026 | CFP is Open until December 15, 2026'),
      event_with(name: 'Closed Call Ignored', status: 'CFP is Closed until November 2, 2026 | Call for Papers is Open until December 10, 2026'),
      event_with(name: 'Expired Call Ignored', status: 'CFP is Open until October 31, 2026 | Call for Papers is Open until November 30, 2026'),
      event_with(name: 'Multiple Tracks', status: 'CFP is Open until December 20, 2026 | Call for Speakers is Open until November 20, 2026'),
      event_with(name: 'Mandatory Abstract', status: 'Research CFP is Open: mandatory abstracts due November 15, 2026 and full papers due on November 20, 2026'),
      event_with(name: 'Undated With Registration', status: 'Registration is Open until November 1, 2026 | CFP is Open')
    ]

    cfps = Newsletter.open_cfps(events, Date.new(2026, 11, 1))

    assert_equal [
      'Mandatory Abstract', 'Multiple Tracks', 'Expired Call Ignored',
      'Closed Call Ignored', 'Discount Deadline Ignored', 'Undated With Registration'
    ], cfps.map(&:name)
    assert_empty Newsletter.open_cfps([events[4]], Date.new(2026, 11, 1), as_of: Date.new(2026, 11, 16))
  end

  def test_open_cfp_requires_an_affirmative_state_in_the_cfp_clause
    events = [
      event_with(name: 'Closed CFP', status: 'CFP is Closed | Registration is Open'),
      event_with(name: 'Closed Reverse CFP', status: 'Registration is Open, CFP is Closed'),
      event_with(name: 'Future CFP', status: 'CFP is not open yet'),
      event_with(name: 'Open CFP', status: 'CFP is Open | Registration is Closed'),
      event_with(name: 'Open CFP First', status: 'CFP is now open, registration is closed'),
      event_with(name: 'Open CFP Last', status: 'Registration is closed, CFP is now open'),
      event_with(name: 'Open CFP Before Conjunction', status: 'CFP is open, but registration is closed'),
      event_with(name: 'Closed Repeated CFP', status: 'CFP is open, but the CFP has closed'),
      event_with(
        name: 'Closed Repeated Call',
        status: 'Call for proposals is open, but the call for proposals has closed'
      ),
      event_with(name: 'Open Papers', status: 'Registration is Open | Call for Papers is Open'),
      event_with(name: 'Colon CFP', status: 'CFP: Open'),
      event_with(name: 'Historic Open CFP', status: 'Call for proposals has been open since January 1')
    ]

    cfps = Newsletter.open_cfps(events, Date.new(2026, 11, 1))

    assert_equal [
      'Colon CFP',
      'Historic Open CFP',
      'Open CFP',
      'Open CFP Before Conjunction',
      'Open CFP First',
      'Open CFP Last',
      'Open Papers'
    ], cfps.map(&:name)
  end

  def test_ordinary_registration_does_not_enter_global_status_lists
    catalog = Newsletter.load_catalog(FIXTURE)
    target_month = Date.new(2026, 11, 1)

    discount_names = Newsletter.upcoming_discounts(catalog.events, target_month).map(&:name)
    cfp_names = Newsletter.open_cfps(catalog.events, target_month).map(&:name)

    refute_includes discount_names, 'Registration Only Conference'
    refute_includes cfp_names, 'Registration Only Conference'
  end

  def test_rendered_draft_follows_the_editorial_section_order
    catalog = Newsletter.load_catalog(FIXTURE)
    draft = Newsletter.render(catalog, Date.new(2026, 11, 1))

    headings = [
      '## November 2026',
      '## December 2026',
      '## January 2027',
      '## Upcoming discounts',
      '## Open CFPs'
    ]

    positions = headings.map { |heading| draft.index(heading) }
    refute_includes positions, nil
    assert_equal positions.sort, positions
    assert_includes draft, '**Status:** Registration is Open and Free'
    assert_includes draft, '[Early Bird Registration is Open](<https://example.com/tickets?utm_source=testingconferences&plan=early>) until December 1, 2026'
    assert_includes draft, '### [Open CFP Conference](<https://example.com/open-cfp?utm_source=testingconferences>)'
    refute_includes draft, '### [Registration Only Conference]'
  end

  def test_rendered_draft_contains_no_editorial_placeholders_or_review_report
    draft = Newsletter.render(Newsletter.load_catalog(FIXTURE), Date.new(2026, 11, 1))
    refute_includes draft, '<!-- EDITOR:'
    refute_includes draft, '## Sponsor'
    refute_includes draft, 'before sending'
    refute_includes draft, 'Date To Be Announced Conference'
  end

  def test_separate_report_surfaces_unparseable_dates_for_review
    report = Newsletter.render_review(Newsletter.load_catalog(FIXTURE), Date.new(2026, 11, 1))
    assert_includes report, 'Date To Be Announced Conference — `2027 TBA`'
    assert_includes report, 'Missing Date Conference — missing date'
  end

  def test_rendered_event_omits_missing_optional_status
    draft = Newsletter.render(Newsletter.load_catalog(FIXTURE), Date.new(2026, 11, 1))
    january_section = draft[/## January 2027\n(.*?)## Upcoming discounts/m, 1]

    assert_includes january_section, 'January Conference'
    refute_includes january_section, '**Status:**'
  end

  def test_empty_window_still_renders_three_months_and_placeholders
    draft = Newsletter.render(Newsletter.load_catalog(FIXTURE), Date.new(2028, 1, 1))

    assert_includes draft, '## January 2028'
    assert_includes draft, '## February 2028'
    assert_includes draft, '## March 2028'
    assert_equal 3, draft.scan('No conferences or workshops are currently listed for').length
    assert_includes draft, 'No upcoming discounts are currently listed.'
    assert_includes draft, 'No open CFPs are currently listed.'
  end

  def test_rendering_is_byte_deterministic
    catalog = Newsletter.load_catalog(FIXTURE)
    target_month = Date.new(2026, 11, 1)

    assert_equal Newsletter.render(catalog, target_month), Newsletter.render(catalog, target_month)
  end

  def test_default_output_path_uses_the_target_month
    assert_equal(
      File.expand_path('../_drafts/2026-11-newsletter.md', __dir__),
      Newsletter.default_output_path(Date.new(2026, 11, 1))
    )
  end

  def test_cli_writes_an_explicit_output_and_regenerates_identically
    Dir.mktmpdir do |directory|
      output = File.join(directory, 'newsletter.md')
      stdout = StringIO.new
      stderr = StringIO.new

      first_status = Newsletter.run(
        ['--month', '2026-11', '--as-of', '2026-11-01', '--output', output],
        data_file: FIXTURE,
        stdout: stdout,
        stderr: stderr
      )
      first_content = File.binread(output)
      second_status = Newsletter.run(
        ['--month', '2026-11', '--as-of', '2026-11-01', '--output', output],
        data_file: FIXTURE,
        stdout: StringIO.new,
        stderr: StringIO.new
      )

      assert_equal 0, first_status
      assert_equal 0, second_status
      assert_equal first_content, File.binread(output)
      assert_equal "Newsletter draft written to #{output}\nReview report written to #{output.sub(/\.md\z/, '')}-review.md\n", stdout.string
      assert_empty stderr.string
    end
  end

  def test_cli_rejects_missing_month_with_a_useful_error
    stderr = StringIO.new

    status = Newsletter.run([], data_file: FIXTURE, stdout: StringIO.new, stderr: stderr)

    assert_equal 1, status
    assert_equal "Missing required option: --month YYYY-MM\n", stderr.string
  end

  def test_invalid_data_does_not_overwrite_an_existing_draft
    Dir.mktmpdir do |directory|
      output = File.join(directory, 'newsletter.md')
      invalid_data = File.join(directory, 'invalid.yml')
      File.write(output, 'editorial changes')
      File.write(invalid_data, "not: an array\n")
      stderr = StringIO.new

      status = Newsletter.run(
        ['--month', '2026-11', '--as-of', '2026-11-01', '--output', output],
        data_file: invalid_data,
        stdout: StringIO.new,
        stderr: stderr
      )

      assert_equal 1, status
      assert_equal 'editorial changes', File.read(output)
      assert_includes stderr.string, 'Expected an array'
    end
  end

  def test_cli_rejects_output_outside_allowed_roots
    stderr = StringIO.new

    status = Newsletter.run(
      ['--month', '2026-11', '--output', File.join(Newsletter::ROOT, 'newsletter.md')],
      data_file: FIXTURE,
      stdout: StringIO.new,
      stderr: stderr
    )

    assert_equal 1, status
    assert_includes stderr.string, 'Output path must be inside'
  end

  def test_cli_rejects_an_existing_output_symlink
    Dir.mktmpdir do |directory|
      protected_file = File.join(directory, 'protected.md')
      output = File.join(directory, 'newsletter.md')
      File.write(protected_file, 'keep this content')
      begin
        File.symlink(protected_file, output)
      rescue Errno::EACCES, Errno::EPERM, NotImplementedError
        skip 'Creating symlinks is not permitted on this host'
      end
      stderr = StringIO.new

      status = Newsletter.run(
        ['--month', '2026-11', '--as-of', '2026-11-01', '--output', output],
        data_file: FIXTURE,
        stdout: StringIO.new,
        stderr: stderr
      )

      assert_equal 1, status
      assert_equal 'keep this content', File.read(protected_file)
      assert File.symlink?(output)
      assert_includes stderr.string, 'Output path must not be a symlink'
    end
  end

  private

  def event_with(name:, status: '', url: 'https://example.com/event', dates: 'November 18, 2026')
    range = Newsletter.parse_date_range(dates)
    Newsletter::Event.new(
      source: {
        'name' => name,
        'location' => 'Online',
        'dates' => dates,
        'url' => url,
        'status' => status
      },
      start_date: range.start_date,
      end_date: range.end_date
    )
  end
end
