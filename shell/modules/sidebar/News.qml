import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    property var request: null
    readonly property bool isFetching: root.request !== null

    readonly property var feeds: ({
            fedora: "https://fedoramagazine.org/feed/",
            arch: "https://archlinux.org/feeds/news/",
            ubuntu: "https://ubuntu.com/blog/feed",
            debian: "https://www.debian.org/News/news.en.rss",
            opensuse: "https://news.opensuse.org/feed/"
        })
    // A derivative without its own feed reads the one of the distro it is built on.
    readonly property string distroId: [SysInfo.osId, ...SysInfo.osIdLike].find(id => id in root.feeds) ?? "arch"
    property string errorMessage: ""

    readonly property color cBgHigh: Colours.tPalette.m3surfaceContainerHigh
    readonly property color cBgHighest: Colours.tPalette.m3surfaceContainerHighest
    readonly property color cOnSurface: Colours.palette.m3onSurface
    readonly property color cOnSurfaceVariant: Colours.palette.m3onSurfaceVariant
    readonly property color cError: Colours.palette.m3error
    readonly property string newsTitle: {
        switch (root.distroId) {
        case "fedora":
            return qsTr("Fedora News");
        case "ubuntu":
            return qsTr("Ubuntu News");
        case "debian":
            return qsTr("Debian News");
        case "opensuse":
            return qsTr("openSUSE News");
        default:
            return qsTr("Arch Linux News");
        }
    }

    Component.onCompleted: fetchNews()
    // The answer can arrive after the sidebar closed and took this page with it.
    Component.onDestruction: {
        const pending = root.request;
        root.request = null;
        pending?.abort();
    }

    // A number past the last character stays as written; decoding it would throw.
    function decodeEntity(entity: string, number: string): string {
        const code = Number(/^x/i.test(number) ? "0" + number : number);
        return code <= 0x10ffff ? String.fromCodePoint(code) : entity;
    }

    function fetchNews(): void {
        if (root.request)
            return;

        root.errorMessage = "";

        const xhr = new XMLHttpRequest();
        root.request = xhr;
        xhr.open("GET", root.feeds[root.distroId]);
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || root.request !== xhr)
                return;
            root.request = null;
            if (xhr.status === 200)
                root.parseNews(xhr.responseText);
            else
                root.errorMessage = qsTr("Failed to fetch news (Status: %1)").arg(xhr.status);
        };
        xhr.send();
    }

    function parseNews(xmlString) {
        newsModel.clear();

        var itemRegex = /<item>([\s\S]*?)<\/item>/g;
        var titleRegex = /<title>(.*?)<\/title>/;
        var linkRegex = /<link>(.*?)<\/link>/;
        var dateRegex = /<pubDate>(.*?)<\/pubDate>/;

        var match;
        while ((match = itemRegex.exec(xmlString)) !== null) {
            var itemContent = match[1];

            var titleMatch = titleRegex.exec(itemContent);
            var linkMatch = linkRegex.exec(itemContent);
            var dateMatch = dateRegex.exec(itemContent);

            if (titleMatch && linkMatch && dateMatch) {
                var title = titleMatch[1].replace(/<!\[CDATA\[(.*?)\]\]>/g, "$1").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#(x[\da-f]+|\d+);/gi, root.decodeEntity);
                var dateStr = dateMatch[1];

                var dateObj = new Date(dateStr);
                var formattedDate = dateObj.toLocaleDateString();
                if (formattedDate === "Invalid Date") formattedDate = dateStr;

                newsModel.append({
                    "title": title,
                    "link": linkMatch[1],
                    "date": formattedDate
                });
            }
        }

        if (newsModel.count === 0) {
            errorMessage = qsTr("No news articles found.");
        }
    }

    ListModel {
        id: newsModel
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: root.newsTitle
                font: Tokens.font.title.medium
                color: root.cOnSurface
            }

            IconButton {
                icon: "refresh"
                onClicked: root.fetchNews()
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.errorMessage !== ""
            text: root.errorMessage
            color: root.cError
            wrapMode: Text.WordWrap
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.isFetching && newsModel.count === 0

            StyledText {
                anchors.centerIn: parent
                text: qsTr("Fetching latest news...")
                color: root.cOnSurfaceVariant
            }
        }

        ListView {
            id: newsListView

            Layout.fillWidth: true
            Layout.fillHeight: true
            model: newsModel
            spacing: Tokens.spacing.small
            clip: true
            visible: !root.isFetching || newsModel.count > 0

            ScrollBar.vertical: StyledScrollBar { flickable: newsListView }

            delegate: StyledRect {
                id: delegateItem

                required property string title
                required property string link
                required property string date

                width: ListView.view.width
                implicitHeight: col.implicitHeight + Tokens.padding.medium * 2
                radius: Tokens.rounding.medium

                color: root.cBgHigh

                StateLayer {
                    radius: parent.radius
                    onClicked: Launch.openUrl(delegateItem.link)
                }

                ColumnLayout {
                    id: col

                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    spacing: Tokens.spacing.extraSmall

                    StyledText {
                        Layout.fillWidth: true
                        text: delegateItem.title
                        font: Tokens.font.label.large
                        color: root.cOnSurface
                        wrapMode: Text.WordWrap
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: delegateItem.date
                        font: Tokens.font.body.small
                        color: root.cOnSurfaceVariant
                    }
                }
            }
        }
    }
}
