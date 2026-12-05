#!/usr/bin/env ruby
# frozen_string_literal: true

require 'json'
require 'net/http'
require 'optparse'
require 'tempfile'

# Copies the existing builder template only. There is deliberately no content
# upload, test, scheduling or sending operation in this client.
module MailchimpDraft
  class Error < StandardError; end

  ROOT = File.expand_path('..', __dir__)
  DEFAULT_SOURCE = 'c58553fb90'
  DEFAULT_RECEIPT = File.join(ROOT, '_drafts', 'mailchimp-draft-receipt.json')

  def self.credentials(env: ENV, root: ROOT)
    return env['MAILCHIMP_API_KEY'] unless env['MAILCHIMP_API_KEY'].to_s.empty?

    path = File.join(root, '.env')
    return unless File.file?(path)
    # Only read a repository dotenv when Git confirms it is ignored.
    require 'open3'
    _, status = Open3.capture2('git', '-C', root, 'check-ignore', '--quiet', '--', '.env', err: File::NULL)
    raise Error, 'Repository .env must be ignored by Git before loading credentials.' unless status.success?

    File.foreach(path) do |line|
      match = line.match(/\A\s*(?:export\s+)?MAILCHIMP_API_KEY\s*=\s*(.*?)\s*\z/)
      next unless match
      value = match[1]
      return value[1...-1] if value.start_with?('"', "'") && value[-1] == value[0]
      return value.sub(/\s+#.*\z/, '').strip
    end
    nil
  rescue SystemCallError
    raise Error, 'Could not load local Mailchimp credentials.'
  end

  class Client
    def initialize(api_key:, transport: nil, expected_data_center: 'us11')
      match = api_key.to_s.match(/\A[^\s]+-(us\d+)\z/)
      raise Error, 'A valid Mailchimp API key with a data-center suffix is required.' unless match
      raise Error, 'Mailchimp account data center does not match the expected account.' unless match[1] == expected_data_center

      @api_key = api_key
      @data_center = match[1]
      @transport = transport || method(:http_request)
      @source_id = nil
      @draft_id = nil
    end

    def campaigns(count: 100, offset: 0)
      raise Error, 'Invalid campaign pagination.' unless count.is_a?(Integer) && count.between?(1, 1000) && offset.is_a?(Integer) && offset >= 0
      request('GET', "/campaigns?count=#{count}&offset=#{offset}")
    end

    def campaign(id)
      request('GET', "/campaigns/#{identifier(id)}")
    end

    def content(id)
      request('GET', "/campaigns/#{identifier(id)}/content")
    end

    def prepare(source: DEFAULT_SOURCE, title:, subject:, preview:, receipt: DEFAULT_RECEIPT, draft: nil)
      @source_id = identifier(source)
      @draft_id = nil
      settings = { 'title' => title, 'subject_line' => subject, 'preview_text' => preview }
      raise Error, 'Title, subject and preview must be nonempty strings.' unless settings.values.all? { |value| value.is_a?(String) && !value.strip.empty? }
      original = campaign(@source_id)
      raise Error, 'Source campaign is not an existing multichannel builder campaign.' unless original['id'] == @source_id && original['content_type'] == 'multichannel'
      template = original.dig('settings', 'template_id')
      raise Error, 'Source template identifier is missing.' if template.nil?
      existing = read_receipt(receipt)
      if existing
        raise Error, 'Receipt belongs to a different source or issue.' unless existing['source_id'] == @source_id && existing['settings'] == settings
        raise Error, 'Explicit draft conflicts with saved receipt.' if draft && existing['draft_id'] && draft != existing['draft_id']
        draft ||= existing['draft_id']
        raise Error, 'Replication outcome is unknown; identify the existing draft explicitly before retrying.' unless draft
      end

      if draft
        @draft_id = identifier(draft)
        raise Error, 'The source campaign can never be edited.' if @draft_id == @source_id
        copy = campaign(@draft_id)
        verify_copy(copy, template)
        # Explicit reuse must identify a copy already titled for this issue or
        # recover the exact draft saved immediately after replication.
        unless existing && existing['draft_id'] == @draft_id
          raise Error, 'Explicit draft does not match the requested issue title.' unless copy.dig('settings', 'title') == title
        end
      else
        write_receipt(receipt, settings, 'replicating')
        copy = mutate('POST', "/campaigns/#{@source_id}/actions/replicate")
        @draft_id = identifier(copy['id'])
        raise Error, 'Replication returned the source campaign.' if @draft_id == @source_id
        write_receipt(receipt, settings, 'replicated')
        verify_copy(campaign(@draft_id), template)
      end

      # Re-read immediately before the sole permitted mutation.
      verify_copy(campaign(@draft_id), template)
      mutate('PATCH', "/campaigns/#{@draft_id}", { 'settings' => settings })
      final = campaign(@draft_id)
      verify_copy(final, template)
      raise Error, 'Draft settings could not be verified.' unless settings.all? { |key, value| final.dig('settings', key) == value }
      write_receipt(receipt, settings, 'template_copied')
      { 'source_id' => @source_id, 'draft_id' => @draft_id, 'status' => 'template_copied',
        'content_type' => final['content_type'], 'template_id' => template }
    end

    # Public for inspection/testing, but fail closed before invoking any transport.
    def request(method, path, body = nil)
      allowed = case method
                when 'GET'
                  body.nil? && path.match?(%r{\A/campaigns(?:\?count=\d+&offset=\d+|/[a-zA-Z0-9]+(?:/content)?)?\z})
                when 'POST'
                  @mutation == [method, path, body] && @source_id && body.nil? && path == "/campaigns/#{@source_id}/actions/replicate"
                when 'PATCH'
                  @mutation == [method, path, body] && @draft_id && @draft_id != @source_id && path == "/campaigns/#{@draft_id}" &&
                    body.is_a?(Hash) && body.keys == ['settings'] && body['settings'].is_a?(Hash) &&
                    !body['settings'].empty? && (body['settings'].keys - %w[title subject_line preview_text]).empty? &&
                    body['settings'].values.all? { |value| value.is_a?(String) }
                else false
                end
      raise Error, 'Mailchimp operation is not permitted by the draft-only client.' unless allowed
      @transport.call(method, path, body)
    rescue Error
      raise
    rescue StandardError
      # Never expose transport exceptions, response bodies or credentials.
      raise Error, 'Mailchimp request failed; inspect the saved receipt before retrying.'
    end

    private

    def mutate(method, path, body = nil)
      @mutation = [method, path, body]
      request(method, path, body)
    ensure
      @mutation = nil
    end

    def identifier(value)
      raise Error, 'Invalid campaign identifier.' unless value.is_a?(String) && value.match?(/\A[a-zA-Z0-9]+\z/)
      value
    end

    def verify_copy(copy, template)
      valid = copy['id'] == @draft_id && @draft_id != @source_id && copy['status'] == 'save' &&
              copy['emails_sent'] == 0 && [nil, ''].include?(copy['send_time']) &&
              copy['content_type'] == 'multichannel' && copy.dig('settings', 'template_id') == template
      raise Error, 'Campaign is not an unsent draft preserving the original builder template.' unless valid
    end

    def read_receipt(path)
      raise Error, 'Receipt cannot be a symbolic link.' if File.symlink?(path)
      return unless File.file?(path)
      receipt = JSON.parse(File.read(path))
      raise Error, 'Invalid draft receipt; inspect it before retrying.' unless receipt.is_a?(Hash)
      receipt
    rescue JSON::ParserError, SystemCallError
      raise Error, 'Could not read draft receipt; do not replicate again until it is resolved.'
    end

    def write_receipt(path, settings, phase)
      raise Error, 'Receipt cannot be a symbolic link.' if File.symlink?(path)
      data = { 'source_id' => @source_id, 'draft_id' => @draft_id, 'settings' => settings, 'phase' => phase }
      temporary = Tempfile.new(['mailchimp-receipt', '.json'], File.dirname(File.expand_path(path)))
      temporary.write(JSON.pretty_generate(data) + "\n")
      temporary.close
      File.rename(temporary.path, path)
    rescue SystemCallError
      raise Error, 'Could not persist draft receipt; stop and inspect existing campaigns before retrying.'
    ensure
      temporary&.close!
    end

    def http_request(method, path, body)
      uri = URI("https://#{@data_center}.api.mailchimp.com/3.0#{path}")
      klass = { 'GET' => Net::HTTP::Get, 'POST' => Net::HTTP::Post, 'PATCH' => Net::HTTP::Patch }.fetch(method)
      request = klass.new(uri)
      request.basic_auth('draft-only-client', @api_key)
      request['Content-Type'] = 'application/json'
      request.body = JSON.generate(body) if body
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 15, read_timeout: 45, max_retries: 0) { |http| http.request(request) }
      raise Error, "Mailchimp returned HTTP #{response.code}; response details omitted." unless response.is_a?(Net::HTTPSuccess)
      JSON.parse(response.body)
    end
  end

  def self.run(args, out: $stdout, err: $stderr)
    options = { source: DEFAULT_SOURCE, receipt: DEFAULT_RECEIPT }
    parser = OptionParser.new do |opts|
      opts.banner = 'Usage: ruby tools/mailchimp_draft.rb --title TITLE --subject SUBJECT --preview TEXT [--source ID] [--draft ID] [--receipt PATH]'
      %i[source title subject preview draft receipt].each { |key| opts.on("--#{key} VALUE") { |value| options[key] = value } }
    end
    parser.parse!(args)
    raise Error, 'Unexpected arguments.' unless args.empty?
    raise Error, 'Title, subject and preview are required.' unless %i[title subject preview].all? { |key| options.key?(key) }
    result = Client.new(api_key: credentials).prepare(**options)
    out.puts("Draft #{result.fetch('draft_id')}: template copied; content must be edited in the existing builder. Nothing sent or scheduled.")
    0
  rescue OptionParser::ParseError
    err.puts('Error: Invalid command options. Credentials must be supplied through the environment or an ignored .env file.')
    1
  rescue Error => e
    err.puts("Error: #{e.message}")
    1
  end
end

exit MailchimpDraft.run(ARGV) if $PROGRAM_NAME == __FILE__
