#!/usr/bin/env ruby
# frozen_string_literal: true

require 'json'
require_relative 'newsletter'

# Local block copy and preview only. Never upload this preview as campaign HTML:
# doing so replaces the original Mailchimp builder's editable document.
module NewsletterBlocks
  SOURCE_CAMPAIGN = 'c58553fb90'
  TEMPLATE_ID = 13
  MONTH_BLOCKS = %w[60 61 62].freeze
  ONLINE_BACKGROUND = '#00ff00'
  FREE_BACKGROUND = '#fefb41'

  module_function

  def run(argv, data_file: Newsletter::DEFAULT_DATA_FILE, stdout: $stdout, stderr: $stderr)
    options = {}
    arguments = argv.dup
    OptionParser.new do |parser|
      parser.banner = 'Usage: ruby tools/newsletter_blocks.rb --month YYYY-MM --as-of YYYY-MM-DD --issue NUMBER --template ORIGINAL.html'
      parser.on('--month YYYY-MM') { |value| options[:month] = value }
      parser.on('--as-of YYYY-MM-DD') { |value| options[:as_of] = value }
      parser.on('--issue NUMBER', Integer) { |value| options[:issue] = value }
      parser.on('--template PATH') { |value| options[:template] = value }
      parser.on('--output-prefix PATH') { |value| options[:prefix] = value }
    end.parse!(arguments)
    raise Newsletter::InputError, 'Unexpected arguments' unless arguments.empty?
    %i[month as_of issue template].each do |key|
      raise Newsletter::InputError, "Missing required option: --#{key.to_s.tr('_', '-')}" unless options[key]
    end
    month = Newsletter.parse_target_month(options[:month])
    cutoff = [month, Newsletter.parse_as_of(options[:as_of])].max
    catalog = Newsletter.load_catalog(data_file)
    blocks = build(catalog, month, as_of: cutoff, issue: options[:issue])
    source = File.read(options[:template], encoding: 'UTF-8')
    rendered = preview(source, blocks)
    prefix = options[:prefix] || Newsletter.default_output_path(month).sub(/\.md\z/, '')
    markdown = Newsletter.render(catalog, month, as_of: cutoff)
    text = markdown.gsub(/\[([^\]]+)\]\(<([^>]+)>\)/, '\1 (\2)').gsub(/^\#{1,3} /, '').gsub('**', '')
    payload = { source_campaign_id: SOURCE_CAMPAIGN, expected_content_type: 'multichannel', template_id: TEMPLATE_ID,
                month: month.strftime('%Y-%m'), as_of: cutoff.iso8601, issue: options[:issue],
                remove_blocks: ['7'], blocks: blocks }
    outputs = {
      "#{prefix}.md" => markdown,
      "#{prefix}.txt" => text,
      "#{prefix}-blocks.json" => JSON.pretty_generate(payload) + "\n",
      "#{prefix}-preview.html" => rendered,
      "#{prefix}-review.md" => Newsletter.render_review(catalog, month, as_of: cutoff)
    }
    outputs.each_key { |path| Newsletter.send(:resolve_output_path, path) }
    outputs.each { |path, content| Newsletter.send(:write_draft, path, content) }
    stdout.puts "Local review artifacts written to #{File.expand_path(prefix)}*"
    stdout.puts 'Preview only. Edit the existing Mailchimp blocks; never import this HTML as campaign content.'
    0
  rescue Newsletter::InputError, OptionParser::ParseError, SystemCallError => error
    stderr.puts error.message
    1
  end

  def build(catalog, month, as_of:, issue:)
    raise Newsletter::InputError, 'Issue number must be positive' unless issue.is_a?(Integer) && issue.positive?

    cutoff = [month, as_of].max
    groups = Newsletter.group_for_window(catalog.events, month, as_of: cutoff)
    blocks = {
      '7' => '',
      '14' => '<p style="text-align: center;" class="last-child"><span style="color: #808080;"><em><span style="font-size: 12px">' \
              "Welcome to Newsletter ##{issue}</span></em></span></p>"
    }
    groups.each_with_index do |(date, events), index|
      blocks[MONTH_BLOCKS.fetch(index)] = collection(date.strftime('%B %Y'), events, as_of: cutoff, level: 1)
    end
    discounts = Newsletter.upcoming_discounts(catalog.events, month, as_of: cutoff)
    years = ([month.year] + discounts.map { |event| event.start_date.year }).uniq.sort.join(' / ')
    blocks['26'] = collection("Discounts for #{years}", discounts, as_of: cutoff, kind: :discount)
    blocks['32'] = collection('Open CFPs', Newsletter.open_cfps(catalog.events, month, as_of: cutoff), as_of: cutoff, kind: :cfp)
    blocks
  end

  def event_html(event, as_of:, kind: nil)
    status = Newsletter.filtered_status(event.status, as_of: as_of)
    if kind
      pattern = kind == :discount ? Newsletter::DISCOUNT_PATTERN : Newsletter::CFP_PATTERN
      status = status.split(/\s*\|\s*/).select { |clause| plain(clause).match?(pattern) }.join(' | ')
    end
    lines = [
      "<a href=\"#{escape(event.url)}\"><strong>#{escape(event.name)}</strong></a>",
      "<strong>Location:</strong> #{highlight(escape(event.location), online: true)}",
      "<strong>Dates:</strong> #{escape(event.dates)}"
    ]
    lines << "<strong>Status:</strong> #{safe_status(status)}" unless plain(status).empty?
    '<p class="mcePastedContent">' + lines.join('<br>') + '</p>'
  end

  def collection(title, events, as_of:, level: 2, kind: nil)
    heading = "<h#{level} class=\"mcePastedContent\"><strong>#{escape(title)}</strong></h#{level}>"
    content = if events.empty?
                '<p class="mcePastedContent">No events currently listed.</p>'
              else
                events.map { |event| event_html(event, as_of: as_of, kind: kind) }.join('<p class="mcePastedContent"><br></p>')
              end
    heading + '<p class="mcePastedContent"><br></p>' + content
  end

  def preview(source_html, blocks)
    html = source_html.dup
    blocks.each do |id, content|
      # This pinned template uses flat text-block divs. Refuse a changed structure.
      pattern = %r{(<div\b[^>]*data-block-id="#{Regexp.escape(id)}"[^>]*>)(.*?)(</div>)}m
      matches = html.scan(pattern)
      raise Newsletter::InputError, "Expected one original template block #{id}" unless matches.length == 1
      raise Newsletter::InputError, "Nested div in template block #{id}; review template mapping" if matches.first[1].match?(/<div\b/)

      html.sub!(pattern) { "#{Regexp.last_match(1)}#{content}#{Regexp.last_match(3)}" }
    end
    remove_sponsor_row(html) if blocks['7'] == ''
    html
  end

  def safe_status(value)
    links = []
    text = value.gsub(%r{<(script|style)\b[^>]*>.*?</\1>}mi, '')
    text = text.gsub(%r{<a\b[^>]*href=(['"])(.*?)\1[^>]*>(.*?)</a>}mi) do
      url = CGI.unescapeHTML(Regexp.last_match(2))
      label = highlight(escape(plain(Regexp.last_match(3))))
      uri = URI.parse(url) rescue nil
      link = uri.is_a?(URI::HTTP) && !uri.host.to_s.empty? ? "<a href=\"#{escape(url)}\">#{label}</a>" : label
      links << link
      "NEWSLETTERSAFELINK#{links.length - 1}TOKEN"
    end
    text = highlight(escape(plain(text)))
    links.each_with_index { |link, index| text = text.sub("NEWSLETTERSAFELINK#{index}TOKEN", link) }
    text
  end

  def highlight(text, online: false)
    return text.gsub(/\bOnline\b/i) { |word| "<span style=\"background-color: #{ONLINE_BACKGROUND}\">#{word}</span>" } if online

    text = text.gsub(/\bFree\b/i) { |word| "<span style=\"background-color: #{FREE_BACKGROUND}\">#{word}</span>" }
    text.gsub(/\b(?:#{Newsletter::MONTH_PATTERN})\s+\d{1,2},\s+\d{4}\b/) { |date| "<strong>#{date}</strong>" }
  end

  def plain(value)
    CGI.unescapeHTML(value.to_s.gsub(%r{<[^>]+>}, ' ')).gsub(/\s+/, ' ').strip
  end

  def escape(value)
    CGI.escapeHTML(CGI.unescapeHTML(value.to_s))
  end

  def remove_sponsor_row(html)
    start = html.index(/<tr>\s*<td\b[^>]*id="gutterContainerId-7"/)
    raise Newsletter::InputError, 'Original sponsor row not found; review template mapping' unless start

    depth = 0
    html.to_enum(:scan, %r{</?tr\b[^>]*>}i).each do
      match = Regexp.last_match
      next if match.begin(0) < start

      depth += match[0].start_with?('</') ? -1 : 1
      if depth.zero?
        html[start...match.end(0)] = ''
        break
      end
    end
    raise Newsletter::InputError, 'Unbalanced original sponsor row' unless depth.zero?

    html
  end
  private_class_method :collection, :safe_status, :highlight, :plain, :escape, :remove_sponsor_row
end

exit NewsletterBlocks.run(ARGV) if $PROGRAM_NAME == __FILE__
