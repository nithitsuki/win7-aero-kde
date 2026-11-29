/*
    SPDX-FileCopyrightText: 2026 win7-aero-kde contributors
    SPDX-License-Identifier: GPL-3.0-or-later

    Clean-room QML reimplementation of the Windows 7 Calendar gadget.
    The artwork in contents/images/ is Microsoft's and is copied from the
    user's Windows 7 installation by the installer; it is not part of this
    repository.
*/

import QtQuick
import QtQuick.Controls as QQC2

import org.kde.kirigami as Kirigami

Kirigami.ScrollablePage {
    id: page

    // Plasma 6's configuration dialog only tracks the keys this page exposes
    // as cfg_<key> properties: it fills them from the configuration map when
    // the page opens and writes them back when the user applies the dialog.
    // Reading and writing plasmoid.configuration directly, as this page used
    // to do, is invisible to the dialog, so Apply and Cancel did nothing.
    //
    // view is a string shared by two radio buttons, and zoom/shownDate are
    // only changed by the button below, so none of the three can alias a
    // single control's value; plain properties with the kcfg defaults will do.
    property string cfg_view: "double"
    property string cfg_zoom: "month"
    property string cfg_shownDate: ""

    Kirigami.FormLayout {
        QQC2.RadioButton {
            Kirigami.FormData.label: i18n("View:")

            text: i18n("Month and day page")
            checked: page.cfg_view !== "day"
            onToggled: {
                if (checked) {
                    page.cfg_view = "double"
                }
            }
        }

        QQC2.RadioButton {
            text: i18n("Single day")
            checked: page.cfg_view === "day"
            onToggled: {
                if (checked) {
                    page.cfg_view = "day"
                }
            }
        }

        QQC2.Button {
            Kirigami.FormData.label: i18n("Date:")

            text: i18n("Show today")
            onClicked: {
                // An empty shownDate means "follow today"; the month zoom
                // brings the upper page back to the grid as the original
                // settings button did.
                page.cfg_shownDate = ""
                page.cfg_zoom = "month"
            }
        }
    }
}
