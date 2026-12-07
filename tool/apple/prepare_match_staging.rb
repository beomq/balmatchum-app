# Local-only preparation. No git, network, or portal operations.
require 'match'
require 'openssl'
require 'open3'
require 'fileutils'
require 'tmpdir'
require 'digest'

File.umask(0o077)
source = File.expand_path('~/Downloads/balmatchum_signing/apple')
password = File.read(File.join(source, 'signing/p12-password.txt')).strip
match_password = File.read(File.join(source, 'signing/match-password.txt')).strip
abort 'Empty password file' if password.empty? || match_password.empty?
stage = Dir.mktmpdir('balmatchum-match-encrypted-')
begin
  pem, _stderr, status = Open3.capture3('openssl', 'pkcs12', '-legacy',
    '-in', File.join(source, 'signing/beomseok.p12'), '-nodes', '-passin', 'stdin',
    stdin_data: password + "\n")
  abort 'P12 decode failed' unless status.success?
  key = OpenSSL::PKey.read(pem)
  cert = OpenSSL::X509::Certificate.new(pem)
  expected = '854f9baf7ff80f154488723861262200c0f9960d'
  abort 'Certificate mismatch' unless Digest::SHA1.hexdigest(cert.to_der) == expected
  abort 'Private key mismatch' unless cert.check_private_key(key)
  # match imports its stored P12 without a separate P12 password; encryption
  # at rest is provided by match itself. Normalize only inside restricted temp.
  p12 = OpenSSL::PKCS12.create('', 'Apple Distribution', key, cert).to_der
  files = {
    'certs/distribution/848N8ZSD6A.cer' => cert.to_der,
    'certs/distribution/848N8ZSD6A.p12' => p12
  }
  {
    'com.beomq.balmatchum' => 'ios/prod/Balmatchum_AppStore.mobileprovision',
    'com.beomq.balmatchum.watchkitapp' => 'watch/prod/Balmatchum_Watch_AppStore.mobileprovision',
    'com.beomq.balmatchum.dev' => 'ios/dev/Balmatchum_Dev_AppStore.mobileprovision',
    'com.beomq.balmatchum.dev.watchkitapp' => 'watch/dev/Balmatchum_Dev_Watch_AppStore.mobileprovision'
  }.each do |bundle, relative|
    files["profiles/appstore/AppStore_#{bundle}.mobileprovision"] = File.binread(File.join(source, 'profiles', relative))
  end
  cipher = Match::Encryption::OpenSSL.new(working_directory: stage)
  files.each do |relative, bytes|
    path = File.join(stage, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.binwrite(path, bytes)
    cipher.send(:encrypt_specific_file, path: path, password: match_password, version: 2)
  end
  Dir.mktmpdir('balmatchum-match-verify-') do |verify|
    files.each do |relative, expected_bytes|
      copy = File.join(verify, File.basename(relative))
      FileUtils.cp(File.join(stage, relative), copy)
      cipher.send(:decrypt_specific_file, path: copy, password: match_password)
      actual = File.binread(copy)
      raise 'Roundtrip mismatch' unless actual == expected_bytes
      if relative.end_with?('.p12')
        imported = OpenSSL::PKCS12.new(actual, '')
        raise 'Imported key mismatch' unless imported.certificate.check_private_key(imported.key)
        raise 'Imported certificate mismatch' unless Digest::SHA1.hexdigest(imported.certificate.to_der) == expected
      end
      File.delete(copy)
    end
  end
  puts "Encrypted staging: #{stage}"
  puts 'Match v2 encryption / decryption and PKCS12 parse-import: PASS'
  files.each_key { |relative| puts "#{relative} SHA256=#{Digest::SHA256.file(File.join(stage, relative)).hexdigest}" }
rescue Exception
  FileUtils.remove_entry_secure(stage) if File.directory?(stage)
  warn 'Preparation failed; restricted staging removed.'
  exit 1
end
