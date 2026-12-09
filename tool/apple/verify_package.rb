require 'open3'
require 'json'
require 'digest'
require 'tmpdir'
require 'cfpropertylist'

module ApplePackage
  def self.command(*args)
    out, _err, status = Open3.capture3(*args)
    raise "Package verification failed: #{args.first}" unless status.success?
    out
  end

  def self.plist(path)
    CFPropertyList.native_types(CFPropertyList::List.new(file: path).value)
  end

  def self.verify_app(app, bundle, number)
    info = plist(File.join(app, 'Info.plist'))
    purpose = info['NSHealthShareUsageDescription']
    raise 'Missing HealthKit purpose: NSHealthShareUsageDescription' unless purpose.is_a?(String) && !purpose.strip.empty?
    raise 'HealthKit capability not verified' unless info['BalmatchumHealthKitCapabilityVerified'] == true
    raise 'Watch companion excluded from first release' if File.exist?(File.join(app, 'Watch'))
    raise 'Bundle/build mismatch' unless info['CFBundleIdentifier'] == bundle && info['CFBundleVersion'] == number
    command('codesign', '--verify', '--deep', '--strict', app)
    Dir.mktmpdir('apple-profile-check-') do |temp|
      profile_path = File.join(temp, 'profile.plist')
      File.write(profile_path, command('security', 'cms', '-D', '-i', File.join(app, 'embedded.mobileprovision')))
      entitlements_path = File.join(temp, 'entitlements.plist')
      File.write(entitlements_path, command('codesign', '-d', '--entitlements', ':-', app))
      signed_entitlements = plist(entitlements_path)
      [plist(profile_path).fetch('Entitlements'), signed_entitlements].each do |entitlements|
        raise 'Signing entitlement mismatch' unless entitlements['application-identifier'] == "Q4E6NKD9VN.#{bundle}" && entitlements['com.apple.developer.team-identifier'] == 'Q4E6NKD9VN' && entitlements['get-task-allow'] == false
        raise 'Missing HealthKit entitlement' unless entitlements['com.apple.developer.healthkit'] == true
      end
      # ITMS-90683 requires this even when authorization shares no types.
      update = info['NSHealthUpdateUsageDescription']
      raise 'Missing HealthKit purpose: NSHealthUpdateUsageDescription' unless update.is_a?(String) && !update.strip.empty?
    end
    command('plutil', '-lint', File.join(app, 'Frameworks/Flutter.framework/PrivacyInfo.xcprivacy'))
  end

  def self.verify!(archive:, ipa:, bundle:, number:)
    verify_app(File.join(archive, 'Products/Applications/Runner.app'), bundle, number)
    Dir.mktmpdir('apple-ipa-check-') do |temp|
      command('ditto', '-x', '-k', ipa, temp)
      verify_app(File.join(temp, 'Payload/Runner.app'), bundle, number)
    end
    evidence = { bundle: bundle, build: number, sha: ENV['GITHUB_SHA'],
      ipa_sha256: Digest::SHA256.file(ipa).hexdigest, archive_and_ipa_verified: true }
    File.write(File.join(File.dirname(archive), 'identity-evidence.json'), JSON.pretty_generate(evidence))
    puts "APPLE_SIGNED_PACKAGE_VERIFIED bundle=#{bundle} build=#{number} ipa_sha256=#{evidence[:ipa_sha256]}"
  end
end
