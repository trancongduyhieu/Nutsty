cmake_minimum_required(VERSION 3.22)
project(NutstyMobile LANGUAGES CXX)
find_package(Qt6 6.12 REQUIRED COMPONENTS Quick QuickControls2 Svg)
qt_standard_project_setup(REQUIRES 6.12)
qt_add_executable(NutstyMobile main.cpp)
target_link_libraries(NutstyMobile PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Svg)
set_target_properties(NutstyMobile PROPERTIES
    QT_ANDROID_PACKAGE_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/package"
    QT_ANDROID_PACKAGE_NAME "com.nutsty.mobile"
    QT_ANDROID_MIN_SDK_VERSION 28
    QT_ANDROID_TARGET_SDK_VERSION 36
    QT_ANDROID_COMPILE_SDK_VERSION 36
    QT_ANDROID_VERSION_CODE 1
    QT_ANDROID_VERSION_NAME "0.1"
    QT_QML_IMPORT_PATH "${CMAKE_CURRENT_SOURCE_DIR}/../../compat")

# Package just the shared components used by this screen.
set(repo "${CMAKE_CURRENT_SOURCE_DIR}/../..")
set(shared
    components/AppIcon.qml components/RoundedImage.qml components/cover_art.js
    components/LiquidGlass.qml assets/shaders/liquid_glass_frost.frag.qsb
    components/Theme.qml components/AppFonts.qml components/I18n.qml
    assets/shaders/rounded_image.frag.qsb
    assets/shaders/cover_feather.frag.qsb
    assets/app-icons/honey.png
    assets/fonts/Inter-Regular.ttf assets/fonts/Inter-SemiBold.ttf
    assets/fonts/Inter-Bold.ttf assets/fonts/Inter-OFL.txt
    assets/fonts/InstrumentSerif-Regular.ttf assets/fonts/InstrumentSerif-Italic.ttf
    assets/fonts/PlayfairDisplay.ttf assets/fonts/PatrickHand-Regular.ttf
    assets/fonts/BeVietnamPro-Regular.ttf assets/fonts/BeVietnamPro-Italic.ttf
    assets/fonts/BeVietnamPro-Light.ttf assets/fonts/BeVietnamPro-LightItalic.ttf
    assets/fonts/BeVietnamPro-SemiBold.ttf
    assets/fonts/BeVietnamPro-Bold.ttf assets/fonts/BeVietnamPro-BoldItalic.ttf
    assets/fonts/Lora.ttf assets/fonts/Lora-Italic.ttf
    assets/fonts/Nunito.ttf assets/fonts/Nunito-Italic.ttf)
foreach(icon IN ITEMS go-next nutsty-outline audio-volume-high folder-music go-up media-playback-pause media-playback-start
                      media-skip-backward media-skip-forward go-home
                      system-search chat-message-new system-users favorite-border
                      emblem-favorite audio-only)
    list(APPEND shared assets/icons/${icon}-symbolic.svg)
endforeach()
list(TRANSFORM shared PREPEND "${repo}/")
qt_add_resources(NutstyMobile shared PREFIX "/" BASE "${repo}" FILES ${shared})
qt_add_resources(NutstyMobile app PREFIX "/mobile/android" FILES
    Main.qml CatalogRequest.qml SongResults.qml OnlineSong.qml MusicSearch.qml Navigation.qml Lobby.qml TrackList.qml PlayerSheet.qml ActionButton.qml
    cover.jpg salt-air.jpg last-light.jpg)
set_source_files_properties(shared.qmldir PROPERTIES QT_RESOURCE_ALIAS "qmldir")
qt_add_resources(NutstyMobile modules PREFIX "/components" FILES shared.qmldir)
qt_add_resources(NutstyMobile compat PREFIX "/compat" BASE "${repo}/compat" FILES
    "${repo}/compat/Quickshell/QuickshellSingleton.qml")
set_source_files_properties(quick.qmldir PROPERTIES QT_RESOURCE_ALIAS "qmldir")
qt_add_resources(NutstyMobile shim PREFIX "/compat/Quickshell" FILES quick.qmldir)
