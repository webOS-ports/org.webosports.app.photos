/*
 * Copyright (C) 2026 Herman van Hazendonk <github.com@herrie.org>
 *
 * This program is free software: you can redistribute it and/or modify it
 * under the terms of the GNU General Public License version 3, as published
 * by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful, but
 * WITHOUT ANY WARRANTY; without even the implied warranties of
 * MERCHANTABILITY, SATISFACTORY QUALITY, or FITNESS FOR A PARTICULAR
 * PURPOSE.  See the GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program.  If not, see <http://www.gnu.org/licenses/>.
 *
 * SPDX-License-Identifier: GPL-3.0-only
 */

import QtQuick
import QtQuick.Effects

import "../js/Edit.js" as Edit

/*
 * A picture with an edit (js/Edit.js) on it, mirrored, turned and with its
 * effect - not cropped: the whole of it, turned, filling this item. The
 * editor shows one the size of the screen; the one that is saved is the
 * size of the picture.
 */
Item {
    id: stage

    property url source
    // The most the picture is loaded at, either way (it keeps its shape).
    property int maxSize: 2048
    // Off for the one saved: drawn once, at a size nothing else asks for.
    property bool cache: true
    property var edit: Edit.newEdit()
    // The picture as loaded, not turned.
    readonly property int pictureWidth: picture.status === Image.Ready ? picture.implicitWidth : 0
    readonly property int pictureHeight: picture.status === Image.Ready ? picture.implicitHeight : 0
    readonly property alias status: picture.status
    readonly property var look: Edit.look(edit)
    readonly property bool plain: Edit.plain(edit)
    readonly property bool sideways: edit.turns % 2 === 1

    Item {
        id: turned
        anchors.centerIn: parent
        // Before turning: a sideways picture is as wide as the stage is high.
        width: stage.sideways ? stage.height : stage.width
        height: stage.sideways ? stage.width : stage.height
        transform: [
            Scale {
                origin.x: turned.width / 2
                xScale: stage.edit.mirrored ? -1 : 1
            },
            Rotation {
                origin.x: turned.width / 2
                origin.y: turned.height / 2
                angle: stage.edit.turns * 90
            }
        ]

        Image {
            id: picture
            objectName: "editPicture"
            anchors.fill: parent
            source: stage.source
            sourceSize: Qt.size(stage.maxSize, stage.maxSize)
            // As the picture view shows it: the camera's EXIF turn done
            autoTransform: true
            asynchronous: true
            cache: stage.cache
            smooth: true
            visible: stage.plain
        }
        // Only made when there is an effect: it keeps a copy of the picture
        // on the graphics card.
        Loader {
            anchors.fill: parent
            active: !stage.plain
            sourceComponent: MultiEffect {
                objectName: "editEffect"
                source: picture
                autoPaddingEnabled: false
                brightness: stage.look.brightness
                contrast: stage.look.contrast
                saturation: stage.look.saturation
                colorization: stage.look.colorization
                colorizationColor: stage.look.color
            }
        }
    }
}
