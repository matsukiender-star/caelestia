pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Caelestia.Blobs
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

// The wallpaper behind the overview: blurred, or cut to the overview's frame.
Item {
    id: root

    required property var win
    required property DrawerVisibilities visibilities
    readonly property alias loaded: wallpaperLoader.active

    visible: wallpaperLoader.active
    layer.enabled: visible && Config.overview.disableWallpaperBlur && opacity > 0 && opacity < 1
    opacity: root.visibilities.overview && wallpaperLoader.item?.ready ? 1 : 0

    Behavior on opacity { NumberAnimation { duration: root.win.overviewAnimConfig.wallpaperDuration; easing.type: root.win.overviewAnimConfig.easingType } }

    // The mask and blur retain screen-sized textures while hidden.
    // Destroy them with the image once the close animation finishes.
    Loader {
        id: wallpaperLoader

        anchors.fill: parent
        asynchronous: true
        active: root.visibilities.overview || root.opacity > 0
        sourceComponent: Item {
            readonly property bool ready: wallpaperImage.status === Image.Ready

            Item {
                id: scaledWallpaperContainer

                anchors.fill: parent

                Image {
                    id: wallpaperImage

                    readonly property string rawSource: {
                        const cur = Wallpapers.forScreen(root.win.screen?.name ?? "") || Wallpapers.actualCurrent;
                        if (Images.isVideo(cur)) {
                            const hifi = Wallpapers.thumbHifi(cur);
                            return hifi !== "" ? hifi : Wallpapers.getThumbnailHifiPath(cur);
                        }
                        return cur;
                    }

                    anchors.fill: parent
                    scale: 1.0 + (root.win.dynamicBorderThickness / Math.max(1, root.win.overviewBorderThickness)) * 0.1
                    asynchronous: true
                    cache: false
                    fillMode: Image.PreserveAspectCrop
                    source: rawSource ? (rawSource.startsWith("file://") ? rawSource : `file://${rawSource}`) : ""
                    sourceSize: {
                        const dpr = root.win.screen?.devicePixelRatio ?? 1;
                        return Qt.size(Math.max(1, Math.round(root.win.width * dpr)), Math.max(1, Math.round(root.win.height * dpr)));
                    }
                }
            }
            Item {
                id: maskContainer

                anchors.fill: parent

                BlobGroup {
                    id: overviewBlurMask

                    color: "white"
                }
                BlobInvertedRect {
                    anchors.fill: parent
                    anchors.margins: -50
                    group: overviewBlurMask
                    radius: root.win.borderRounding
                    borderLeft: root.win.edgeThicknessLeft - anchors.margins - root.win.sdfBorderOffset
                    borderRight: root.win.edgeThicknessRight - anchors.margins - root.win.sdfBorderOffset
                    borderTop: root.win.edgeThicknessTop - root.win.overviewVerticalOffset - anchors.margins - root.win.sdfBorderOffset
                    borderBottom: root.win.edgeThicknessBottom + root.win.overviewVerticalOffset - anchors.margins - root.win.sdfBorderOffset
                    Config.screen: root.win.screen.name
                }
            }
            ShaderEffectSource {
                id: overviewWallpaperSource

                sourceItem: scaledWallpaperContainer
                anchors.fill: parent
                hideSource: !Config.overview.disableWallpaperBlur
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: overviewWallpaperSource
                autoPaddingEnabled: false
                maskEnabled: Config.overview.disableWallpaperBlur
                maskSource: ShaderEffectSource {
                    sourceItem: maskContainer
                    hideSource: true
                }
                blurEnabled: GlobalConfig.appearance.blur && (Config.overview.enableOverviewBlur || !Config.overview.disableWallpaperBlur)
                blurMax: Config.overview.blurMax
                blur: 1.0
            }
        }
    }
}
