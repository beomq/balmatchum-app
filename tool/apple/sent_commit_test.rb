require 'minitest/autorun'
require 'yaml'
require_relative 'sent_commit'

class AppleSentCommitTest < Minitest::Test
  def run_of(id, branch: 'main')
    { 'id' => id, 'head_branch' => branch, 'html_url' => "https://github.com/run/#{id}" }
  end

  def job(conclusion, name: AppleSentCommit::STEP)
    { 'steps' => [{ 'name' => 'Same-SHA checks', 'conclusion' => 'success' }, { 'name' => name, 'conclusion' => conclusion }] }
  end

  def find(runs, jobs)
    AppleSentCommit.find(runs: runs, jobs: ->(run) { jobs.fetch(run.fetch('id')) })
  end

  def test_finds_the_run_that_sent_this_commit
    sent = run_of(2)
    assert_equal sent, find([run_of(1), sent], 1 => [job('failure')], 2 => [job('success')])
  end

  def test_an_earlier_attempt_of_the_same_run_counts
    again = run_of(1)
    assert_equal again, find([again], 1 => [job('success'), job(nil)])
  end

  def test_nothing_was_sent
    # Failed before Apple took it, only verified, still going on, or without any job.
    [[job('failure')], [job('skipped')], [job(nil)], [{ 'steps' => nil }], []].each do |jobs|
      assert_nil find([run_of(1)], 1 => jobs)
    end
    assert_nil find([], {})
  end

  def test_a_run_of_another_branch_sent_another_app
    # The commit may be the end of develop as well, and Dev is a different app.
    assert_nil find([run_of(1, branch: 'develop')], 1 => [job('success')])
  end

  def test_the_workflow_asks_before_prod_is_sent_and_says_when_it_was
    file = File.expand_path('../../.github/workflows/apple-upload.yml', __dir__)
    workflow = YAML.load_file(file)
    assert_equal 'read', workflow.fetch('permissions').fetch('actions')
    steps = workflow.fetch('jobs').fetch('signed-build').fetch('steps')
    at = ->(text) { steps.index { |step| step['run'].to_s.include?(text) } }
    ask = at.call('sent_commit.rb')
    send = at.call('run_delivery.rb')
    said = steps.index { |step| step['name'] == AppleSentCommit::STEP }
    assert_operator ask, :<, send
    assert_equal send + 1, said
    assert_equal "env.DELIVERY_MODE == 'upload' && env.DELIVERY_TARGET == 'prod'", steps[ask].fetch('if')
    refute steps[ask].key?('continue-on-error')
    # Also when the wait for App Store Connect failed after Apple had taken the build.
    assert_equal "always() && env.DELIVERY_MODE == 'upload'", steps[said].fetch('if')
    # The studio reads which build was sent from this line, and only when one was.
    assert_equal ['test -s "$RUNNER_TEMP/apple-output/sent"', 'echo "::notice title=Sent build::$(cat "$RUNNER_TEMP/apple-output/sent")"'],
      steps[said].fetch('run').lines(chomp: true)
  end
end
