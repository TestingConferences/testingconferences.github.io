# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require 'stringio'
require_relative '../tools/newsletter_blocks'

class NewsletterBlocksTest < Minitest::Test
  def setup
    @catalog = Newsletter.load_catalog(File.expand_path('fixtures/newsletter/current.yml', __dir__))
    @month = Date.new(2026, 12, 1)
  end

  def test_uses_original_month_blocks_and_keeps_empty_third_month
    blocks = NewsletterBlocks.build(@catalog, @month, as_of: @month, issue: 103)

    assert_includes blocks.fetch('60'), '<strong>December 2026</strong>'
    assert_includes blocks.fetch('61'), '<strong>January 2027</strong>'
    assert_includes blocks.fetch('62'), '<strong>February 2027</strong>'
    assert_includes blocks.fetch('60'), 'December Conference'
    refute_includes blocks.values.join, 'Alpha November Conference'
    assert_equal '<p style="text-align: center;" class="last-child"><span style="color: #808080;"><em><span style="font-size: 12px">Welcome to Newsletter #103</span></em></span></p>', blocks.fetch('14')
    assert_equal '', blocks.fetch('7')
    refute_match(/Hello testing friends|Introduction|recap|Write the introduction/i, blocks.values.join)
  end

  def test_preserves_details_links_and_original_background_colors
    event = Newsletter::Event.new(source: {
      'name' => 'QA & <Lab>', 'location' => 'Paris and Online', 'dates' => 'December 5, 2026',
      'url' => 'https://example.com/?a=1&b=2',
      'status' => '<a href="https://example.com/tickets">Registration is Open and Free</a>'
    }, start_date: @month + 4, end_date: @month + 4)
    html = NewsletterBlocks.event_html(event, as_of: @month)

    assert_includes html, 'QA &amp; &lt;Lab&gt;'
    assert_includes html, 'href="https://example.com/?a=1&amp;b=2"'
    assert_includes html, '<strong>Location:</strong> Paris and <span style="background-color: #00ff00">Online</span>'
    assert_includes html, '<strong>Dates:</strong> December 5, 2026'
    assert_includes html, '<strong>Status:</strong>'
    assert_includes html, 'href="https://example.com/tickets"'
    assert_includes html, '<span style="background-color: #fefb41">Free</span>'
    refute_includes html, 'color: #006b82'
  end

  def test_status_sanitization_preserves_only_safe_links_and_emphasis
    event = @catalog.events.first.dup
    event.source = event.source.merge('status' => '<script>bad()</script><a onclick="bad()" href="javascript:bad()">Free</a> | <a href="https://example.com/cfp?a=1&amp;b=2">CFP is Open</a> until December 15, 2026')
    html = NewsletterBlocks.event_html(event, as_of: @month)

    refute_match(/script|onclick|javascript|bad\(/, html)
    assert_includes html, 'href="https://example.com/cfp?a=1&amp;b=2"'
    assert_includes html, '<strong>December 15, 2026</strong>'
  end

  def test_preview_changes_only_mapped_blocks_and_removes_sponsor_row
    blocks = NewsletterBlocks.build(@catalog, @month, as_of: @month, issue: 103)
    source = '<html><head><style>.original{color:red}</style></head><body><table>'
    source += '<tr><td id="gutterContainerId-7"><table><tr><td><div data-block-id="7">Old Sponsor</div></td></tr></table></td></tr>'
    %w[14 60 61 62 26 32].each { |id| source += "<tr><td><div data-block-id=\"#{id}\" class=\"original\">Old #{id}</div></td></tr>" }
    source += '<tr><td><div data-block-id="43">Original footer *|UNSUB|*</div></td></tr></table></body></html>'
    preview = NewsletterBlocks.preview(source, blocks)

    assert_includes preview, '<style>.original{color:red}</style>'
    assert_includes preview, 'class="original"'
    assert_includes preview, 'Original footer *|UNSUB|*'
    refute_includes preview, 'Old Sponsor'
    refute_includes preview, 'gutterContainerId-7'
    assert_equal preview.scan(/<tr\b/).length, preview.scan('</tr>').length
  end

  def test_refuses_unrecognized_template_instead_of_redesigning
    error = assert_raises(Newsletter::InputError) do
      NewsletterBlocks.preview('<html>Different template</html>', { '60' => 'December' })
    end
    assert_match(/block 60/, error.message)
  end

  def test_cli_requires_original_template_and_writes_separate_review_artifacts
    Dir.mktmpdir do |directory|
      template = File.join(directory, 'template.html')
      source = '<html><body><table><tr><td id="gutterContainerId-7"><div data-block-id="7">Sponsor</div></td></tr>'
      %w[14 60 61 62 26 32].each { |id| source += "<tr><td><div data-block-id=\"#{id}\">Old</div></td></tr>" }
      File.write(template, source + '</table></body></html>')
      prefix = File.join(directory, '2026-12-newsletter')
      status = NewsletterBlocks.run(['--month', '2026-12', '--as-of', '2026-12-01', '--issue', '103', '--template', template, '--output-prefix', prefix],
                                    data_file: NewsletterTestFixture, stdout: StringIO.new, stderr: StringIO.new)

      assert_equal 0, status
      payload = JSON.parse(File.read(prefix + '-blocks.json'))
      assert_equal 'multichannel', payload.fetch('expected_content_type')
      assert_equal ['7'], payload.fetch('remove_blocks')
      assert_equal 103, payload.fetch('issue')
      assert_includes File.read(prefix + '-preview.html'), 'December Conference'
      assert File.file?(prefix + '-review.md')
      refute_includes File.read(prefix + '.txt'), 'Ambiguous or missing event dates'
    end
  end

  NewsletterTestFixture = File.expand_path('fixtures/newsletter/current.yml', __dir__)
end
