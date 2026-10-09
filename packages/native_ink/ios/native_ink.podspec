Pod::Spec.new do |s|
  s.name             = 'native_ink'
  s.version          = '0.1.0'
  s.summary          = '原生低延迟手写画布（PencilKit）'
  s.description      = 'PencilKit 手写画布，供 Flutter 以平台视图嵌入。'
  s.homepage         = 'https://example.invalid/native_ink'
  s.license          = { :type => 'Proprietary' }
  s.author           = { 'aiclass' => 'dev@example.invalid' }
  s.source           = { :path => '.' }
  s.source_files     = 'native_ink/Sources/native_ink/**/*'
  s.dependency 'Flutter'
  s.frameworks       = 'PencilKit'
  s.platform         = :ios, '15.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
  s.resource_bundles = { 'native_ink_privacy' => ['native_ink/Sources/native_ink/PrivacyInfo.xcprivacy'] }
end
