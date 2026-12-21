# Добавляет в Xcode-проект цель виджета. Запускается только в CI и только при
# ENABLE_WIDGET=true, поэтому обычная сборка ничего о виджете не знает.
require 'xcodeproj'

NAME = 'SistemaWidgetExtension'
SOURCES = 'SistemaWidget'
APP_BUNDLE_ID = 'com.almas.system'

root = File.expand_path('../../ios', __dir__)
project = Xcodeproj::Project.open(File.join(root, 'Runner.xcodeproj'))
abort("Цель #{NAME} уже есть") if project.targets.any? { |t| t.name == NAME }
app = project.targets.find { |t| t.name == 'Runner' } or abort('Нет цели Runner')

widget = project.new_target(:app_extension, NAME, :ios, '16.0', nil, :swift)
group = project.main_group.new_group(SOURCES, SOURCES)
shared = app.source_build_phase.files_references.find { |f| f.path == 'AppGroup.swift' }
abort('В цели Runner нет AppGroup.swift') unless shared
widget.add_file_references([group.new_file('SistemaWidget.swift'), shared])
widget.add_system_frameworks(%w[SwiftUI WidgetKit])

widget.build_configurations.each do |config|
  source = app.build_configurations.find { |c| c.name == config.name }
  # Отсюда приходят FLUTTER_BUILD_NAME и FLUTTER_BUILD_NUMBER: версия
  # расширения обязана совпадать с версией приложения.
  config.base_configuration_reference = source&.base_configuration_reference
  config.build_settings.merge!(
    'PRODUCT_BUNDLE_IDENTIFIER' => "#{APP_BUNDLE_ID}.widget",
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'INFOPLIST_FILE' => "#{SOURCES}/Info.plist",
    'GENERATE_INFOPLIST_FILE' => 'NO',
    'SWIFT_VERSION' => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET' => '16.0',
    'TARGETED_DEVICE_FAMILY' => '1',
    'APPLICATION_EXTENSION_API_ONLY' => 'YES',
    'SKIP_INSTALL' => 'YES',
    'CODE_SIGN_STYLE' => 'Automatic',
    'LD_RUNPATH_SEARCH_PATHS' => [
      '$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks'
    ]
  )
end

app.add_dependency(widget)
embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
embedded = embed.add_file_reference(widget.product_reference)
embedded.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# Flutter обрабатывает готовый .app в фазе «Thin Binary». Если расширение
# копируется после неё, Xcode находит цикл зависимостей.
thin = app.build_phases.index { |p| p.display_name == 'Thin Binary' }
abort('Нет фазы Thin Binary') unless thin
app.build_phases.move(embed, thin)

project.save
puts "Добавлена цель #{NAME}"
