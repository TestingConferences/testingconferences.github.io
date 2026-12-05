# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require 'stringio'
require_relative '../tools/mailchimp_draft'

class MailchimpDraftTest < Minitest::Test
  def setup
    @calls = []
    @campaigns = {
      'c58553fb90' => campaign('c58553fb90', 'sent'),
      'abc123' => campaign('abc123', 'save')
    }
    @transport = lambda do |method, path, body|
      @calls << [method, path, body]
      case method
      when 'GET' then @campaigns.fetch(path.split('/').last).dup
      when 'POST' then @campaigns.fetch('abc123').dup
      when 'PATCH'
        @campaigns.fetch('abc123')['settings'].merge!(body.fetch('settings'))
        @campaigns.fetch('abc123').dup
      end
    end
    @client = MailchimpDraft::Client.new(api_key: 'secret-us11', transport: @transport)
  end

  def campaign(id, status)
    { 'id' => id, 'status' => status, 'emails_sent' => status == 'save' ? 0 : 100,
      'send_time' => status == 'save' ? '' : '2026-10-01', 'content_type' => 'multichannel',
      'settings' => { 'template_id' => 111, 'title' => 'Old', 'subject_line' => 'Old', 'preview_text' => 'Old' } }
  end

  def prepare(**options)
    @client.prepare(source: 'c58553fb90', title: 'November', subject: 'Testing events', preview: 'Next three months', **options)
  end

  def test_replicates_template_and_changes_only_new_draft_settings
    Dir.mktmpdir do |dir|
      receipt = File.join(dir, 'receipt.json')
      result = prepare(receipt: receipt)
      assert_equal 'abc123', result.fetch('draft_id')
      assert_equal 'Old', @campaigns['c58553fb90']['settings']['title']
      patch = @calls.find { |method,| method == 'PATCH' }
      assert_equal '/campaigns/abc123', patch[1]
      assert_equal %w[preview_text subject_line title], patch[2]['settings'].keys.sort
      assert_equal 111, @campaigns['abc123']['settings']['template_id']
      assert File.file?(receipt)
      prepare(receipt: receipt)
      assert_equal 1, @calls.count { |method,| method == 'POST' }
    end
  end

  def test_dangerous_or_arbitrary_requests_are_blocked_before_transport
    [['POST', '/campaigns/abc123/actions/send'], ['POST', '/campaigns/abc123/actions/schedule'],
     ['POST', '/campaigns/abc123/actions/test'], ['PUT', '/campaigns/abc123/content'],
     ['GET', '/lists'], ['GET', '//evil.example/campaigns'], ['PATCH', '/campaigns/c58553fb90']].each do |method, path|
      assert_raises(MailchimpDraft::Error) { @client.request(method, path, {}) }
    end
    assert_empty @calls
  end

  def test_patch_cannot_change_recipient_or_template
    Dir.mktmpdir do |dir|
      prepare(receipt: File.join(dir, 'receipt.json'))
      count = @calls.length
      assert_raises(MailchimpDraft::Error) { @client.request('PATCH', '/campaigns/abc123', { 'recipients' => {} }) }
      assert_raises(MailchimpDraft::Error) { @client.request('PATCH', '/campaigns/abc123', { 'settings' => { 'template_id' => 3 } }) }
      assert_raises(MailchimpDraft::Error) { @client.request('PATCH', '/campaigns/abc123', { 'settings' => { 'title' => 'Outside prepare' } }) }
      assert_raises(MailchimpDraft::Error) { @client.request('POST', '/campaigns/c58553fb90/actions/replicate') }
      assert_equal count, @calls.length
    end
  end

  def test_refuses_wrong_source_builder_before_replication
    @campaigns['c58553fb90']['content_type'] = 'template'
    Dir.mktmpdir do |dir|
      assert_raises(MailchimpDraft::Error) { prepare(receipt: File.join(dir, 'receipt.json')) }
    end
    refute @calls.any? { |method,| method == 'POST' }
  end

  def test_refuses_sent_scheduled_or_changed_template_copies
    [{ 'status' => 'sent' }, { 'emails_sent' => 1 }, { 'send_time' => '2026-12-01' },
     { 'content_type' => 'template' }, { 'settings' => { 'template_id' => 999 } }].each do |change|
      @campaigns['abc123'] = campaign('abc123', 'save').merge(change)
      @calls.clear
      Dir.mktmpdir do |dir|
        assert_raises(MailchimpDraft::Error) { prepare(receipt: File.join(dir, 'receipt.json')) }
      end
      refute @calls.any? { |method,| method == 'PATCH' }
    end
  end

  def test_rejects_foreign_receipt_and_source_as_reusable_draft
    Dir.mktmpdir do |dir|
      receipt = File.join(dir, 'receipt.json')
      File.write(receipt, JSON.generate('source_id' => 'other', 'draft_id' => 'abc123'))
      assert_raises(MailchimpDraft::Error) { prepare(receipt: receipt) }
      File.delete(receipt)
      assert_raises(MailchimpDraft::Error) { prepare(receipt: receipt, draft: 'c58553fb90') }
    end
    refute @calls.any? { |method,| %w[POST PATCH].include?(method) }
  end

  def test_unknown_replication_result_is_never_automatically_retried
    transport = lambda do |method, path, body|
      raise IOError, 'connection lost with secret-us11' if method == 'POST'
      @transport.call(method, path, body)
    end
    client = MailchimpDraft::Client.new(api_key: 'secret-us11', transport: transport)
    Dir.mktmpdir do |dir|
      receipt = File.join(dir, 'receipt.json')
      error = assert_raises(MailchimpDraft::Error) do
        client.prepare(source: 'c58553fb90', title: 'November', subject: 'Testing', preview: 'Events', receipt: receipt)
      end
      refute_includes error.message, 'secret'
      assert_raises(MailchimpDraft::Error) { prepare(receipt: receipt) }
    end
  end

  def test_data_center_and_missing_credentials_are_validated_without_echoing_key
    [nil, '', 'secret', 'secret-us11.evil.example', 'secret-eu1'].each do |key|
      error = assert_raises(MailchimpDraft::Error) { MailchimpDraft::Client.new(api_key: key) }
      refute_includes error.message, key if key && !key.empty?
    end
    assert_raises(MailchimpDraft::Error) do
      MailchimpDraft::Client.new(api_key: 'secret-us12', expected_data_center: 'us11')
    end
  end

  def test_cli_never_echoes_an_unsupported_credential_argument
    error = StringIO.new
    assert_equal 1, MailchimpDraft.run(['--api-key=private-secret-us11'], err: error)
    refute_includes error.string, 'private-secret'
  end

  def test_environment_credentials_take_priority_without_reading_local_files
    assert_equal 'env-secret-us11', MailchimpDraft.credentials(env: { 'MAILCHIMP_API_KEY' => 'env-secret-us11' }, root: 'missing-directory')
  end
end
