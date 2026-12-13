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
import QtQuick.Controls
import QtQuick.Controls.LuneOS 2.0

import LunaNext.Common 0.1
import LuneOS.Components 1.0 as LC

import "components"
import "js/Edit.js" as Edit
import "js/Library.js" as Library

/*
 * A picture of the device edited: turned, mirrored, flipped, cropped,
 * made brighter or darker, with more or less contrast and colour, or one
 * of a few effects. Saved as a copy beside it (js/Edit.js's editedPath),
 * never over it; the media indexer finds the copy and the album shows it.
 *
 * The copy is drawn by the graphics card at the picture's own size, up to
 * maxSize pixels a side, and written by Qt: JPEG at Qt's quality, and
 * without the picture's EXIF (the camera's turn is done to the pixels).
 */
Rectangle {
    id: view
    objectName: "editorView"

    property bool isOpen: false
    property var item: null
    property var edit: Edit.newEdit()
    // "rotate", "crop", "adjust" or "effects": the tools below the picture.
    property string mode: "rotate"
    // The crop's shape: "free", "square" or "original" (the picture's).
    property string cropShape: "free"
    property bool saving: false
    // The most pixels a side of the copy: what a graphics card of a
    // TouchPad's age takes as a texture.
    property int maxSize: 4096
    // Where copies go instead of beside the picture, and the time in their
    // names (the tests: several copies a second).
    property string folderOverride: ""
    property var clock: function() { return new Date(); }
    readonly property bool changed: Edit.changed(edit)
    readonly property url source: item ? Library.fileUrl(item.path) : ""

    // The copy written, or not.
    signal saved(string path)
    signal failed(string text)
    signal closed()

    color: "black"
    visible: isOpen

    function open(picture) {
        if (!Edit.canEdit(picture))
            return false;
        item = picture;
        edit = Edit.newEdit();
        mode = "rotate";
        cropShape = "free";
        saving = false;
        isOpen = true;
        return true;
    }

    function close() {
        isOpen = false;
        saving = false;
        item = null;
        closed();
    }

    // Back: changes are asked about first.
    function handleBack() {
        if (!isOpen)
            return false;
        if (saving)
            return true;
        if (!changed) {
            close();
            return true;
        }
        appWindow.confirm.ask({ title: "Discard Changes", message: "Your changes to this picture have not been saved.",
                                acceptText: "Discard", destructive: true, onAccepted: function() { view.close(); } });
        return true;
    }

    function turn(dir) { edit = Edit.turn(edit, dir); }
    function mirror() { edit = Edit.mirror(edit); }
    function flip() { edit = Edit.flip(edit); }
    function reset() {
        edit = Edit.newEdit();
        cropShape = "free";
    }

    function setEffect(key) { edit = Edit.set(edit, "effect", key); }
    function setAdjust(name, value) { edit = Edit.set(edit, name, value); }
    function setCrop(fractions) { edit = Edit.set(edit, "crop", fractions); }

    // width / height the crop keeps to, 0 for any.
    function cropAspect(shape) {
        if (shape === "square")
            return 1;
        if (shape === "original")
            return screenStage.width > 0 && screenStage.height > 0 ? screenStage.width / screenStage.height : 0;
        return 0;
    }

    function setCropShape(shape) {
        cropShape = shape;
        if (shape !== "free")
            setCrop(Edit.centredCrop(cropAspect(shape), screenStage.width, screenStage.height));
    }

    function save() {
        if (saving || !changed || !item)
            return;
        var path = Edit.editedPath(item.path, clock());
        if (folderOverride !== "")
            path = folderOverride + "/" + Library.basename(path);
        saver.path = path;
        saving = true;
    }

    function _finished(ok, path) {
        saving = false;
        if (ok) {
            saved(path);
            close();
        } else {
            failed("The picture could not be saved.");
        }
    }

    // --- the picture --------------------------------------------------------------

    Item {
        id: area
        anchors.top: topBar.bottom
        anchors.bottom: tools.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Units.gu(2)

        // The picture turned, fitted to the area.
        readonly property var turnedSize: Edit.turnedSize(screenStage.pictureWidth, screenStage.pictureHeight,
                                                          view.edit.turns)
        readonly property real fit: turnedSize[0] > 0 && turnedSize[1] > 0
                                    ? Math.min(width / turnedSize[0], height / turnedSize[1]) : 0

        EditStage {
            id: screenStage
            objectName: "editScreenStage"
            anchors.centerIn: parent
            width: Math.round(area.turnedSize[0] * area.fit)
            height: Math.round(area.turnedSize[1] * area.fit)
            source: view.source
            maxSize: Math.ceil(Math.max(view.width, view.height))
            edit: view.edit
        }

        BusyIndicator {
            anchors.centerIn: parent
            running: visible
            visible: screenStage.status === Image.Loading
        }
        Label {
            objectName: "editLoadError"
            anchors.centerIn: parent
            visible: screenStage.status === Image.Error
            text: "The picture could not be opened."
            color: "white"
        }

        // The crop: what is cut away dimmed, and in the crop tools a frame
        // with a handle at each corner, and the inside to move it.
        Item {
            id: cropLayer
            objectName: "cropLayer"
            x: screenStage.x
            y: screenStage.y
            width: screenStage.width
            height: screenStage.height
            visible: width > 0

            readonly property rect px: Qt.rect(view.edit.crop.x * width, view.edit.crop.y * height,
                                                view.edit.crop.w * width, view.edit.crop.h * height)
            readonly property color shade: "#b0000000"

            Rectangle { color: cropLayer.shade; x: 0; y: 0; width: parent.width; height: cropLayer.px.y }
            Rectangle { color: cropLayer.shade; x: 0; y: cropLayer.px.y + cropLayer.px.height; width: parent.width
                        height: parent.height - y }
            Rectangle { color: cropLayer.shade; x: 0; y: cropLayer.px.y; width: cropLayer.px.x
                        height: cropLayer.px.height }
            Rectangle { color: cropLayer.shade; x: cropLayer.px.x + cropLayer.px.width; y: cropLayer.px.y
                        width: parent.width - x; height: cropLayer.px.height }

            Rectangle {
                id: frame
                objectName: "cropFrame"
                visible: view.mode === "crop"
                x: cropLayer.px.x
                y: cropLayer.px.y
                width: cropLayer.px.width
                height: cropLayer.px.height
                color: "transparent"
                border.color: "white"
                border.width: Math.max(1, Units.gu(0.2))

                // Thirds, to compose by.
                Repeater {
                    model: 2
                    Rectangle {
                        x: frame.width * (index + 1) / 3
                        width: 1
                        height: frame.height
                        color: "#80ffffff"
                    }
                }
                Repeater {
                    model: 2
                    Rectangle {
                        y: frame.height * (index + 1) / 3
                        height: 1
                        width: frame.width
                        color: "#80ffffff"
                    }
                }

                // The inside moves it; a corner's handle changes its size.
                Repeater {
                    model: [{ part: "move", name: "cropMove" }, { part: "tl", name: "cropTopLeft" },
                            { part: "tr", name: "cropTopRight" }, { part: "bl", name: "cropBottomLeft" },
                            { part: "br", name: "cropBottomRight" }]
                    MouseArea {
                        id: grip
                        objectName: modelData.name
                        readonly property string part: modelData.part
                        readonly property bool inside: part === "move"
                        readonly property real size: Units.gu(5)
                        x: inside ? Math.min(size / 2, frame.width / 4)
                                  : (part === "tl" || part === "bl" ? 0 : frame.width) - size / 2
                        y: inside ? Math.min(size / 2, frame.height / 4)
                                  : (part === "tl" || part === "tr" ? 0 : frame.height) - size / 2
                        width: inside ? frame.width - 2 * x : size
                        height: inside ? frame.height - 2 * y : size
                        preventStealing: true
                        property point last

                        Rectangle {
                            visible: !grip.inside
                            anchors.centerIn: parent
                            width: Units.gu(2)
                            height: width
                            radius: width / 2
                            color: "white"
                            border.color: "#404040"
                        }

                        onPressed: function(mouse) { last = mapToItem(cropLayer, mouse.x, mouse.y); }
                        onPositionChanged: function(mouse) {
                            var p = mapToItem(cropLayer, mouse.x, mouse.y);
                            cropLayer.drag(part, p.x - last.x, p.y - last.y);
                            last = p;
                        }
                    }
                }
            }

            // dx, dy pixels of the picture on the screen
            function drag(part, dx, dy) {
                var r = Edit.dragCrop({ x: px.x, y: px.y, w: px.width, h: px.height }, part, dx, dy,
                                      view.cropAspect(view.cropShape), width, height, Units.gu(4));
                view.setCrop({ x: r.x / width, y: r.y / height, w: r.w / width, h: r.h / height });
            }
        }
    }

    // --- the bar at the top -------------------------------------------------------

    Rectangle {
        id: topBar
        anchors.left: parent.left
        anchors.right: parent.right
        height: appWindow.headerHeight
        color: "#c0000000"

        IconButton {
            id: backButton
            objectName: "editBackButton"
            anchors.left: parent.left
            anchors.leftMargin: Units.gu(0.5)
            anchors.verticalCenter: parent.verticalCenter
            image: "dark-back-arrow"
            iconSize: Units.gu(1.6)
            onClicked: view.handleBack()
        }
        Label {
            anchors.left: backButton.right
            anchors.right: topButtons.left
            anchors.margins: Units.gu(0.5)
            anchors.verticalCenter: parent.verticalCenter
            text: "Edit"
            color: "white"
            elide: Text.ElideRight
            font.pixelSize: FontUtils.sizeToPixels("medium")
        }
        Row {
            id: topButtons
            anchors.right: parent.right
            anchors.rightMargin: Units.gu(1)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Units.gu(1)

            Button {
                objectName: "editResetButton"
                text: "Reset"
                enabled: view.changed && !view.saving
                onClicked: view.reset()
            }
            Button {
                objectName: "editSaveButton"
                text: view.saving ? "Saving..." : "Save"
                enabled: view.changed && !view.saving && screenStage.status === Image.Ready
                LuneOSButton.mainColor: LuneOSButton.affirmativeColor
                onClicked: view.save()
            }
        }
    }

    // --- the tools ----------------------------------------------------------------

    Rectangle {
        id: tools
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: panel.height + modeBar.height + Units.gu(1)
        color: "#c0000000"
        enabled: !view.saving && screenStage.status === Image.Ready

        Item {
            id: panel
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Units.gu(1)
            height: ({ rotate: rotateTools.height, crop: cropTools.height, adjust: adjustTools.height,
                       effects: effectTools.height })[view.mode]
            readonly property real buttonWidth: (width - Units.gu(1) * 3) / 4
            // "Rotate Left" where it fits; under Rotate, "Left" says as much.
            readonly property bool roomy: buttonWidth >= Units.gu(14)

            Row {
                id: rotateTools
                visible: view.mode === "rotate"
                spacing: Units.gu(1)
                Button { objectName: "rotateLeftButton"; width: panel.buttonWidth; text: panel.roomy ? "Rotate Left" : "Left"
                         onClicked: view.turn(-1) }
                Button { objectName: "rotateRightButton"; width: panel.buttonWidth; text: panel.roomy ? "Rotate Right" : "Right"
                         onClicked: view.turn(1) }
                Button { objectName: "mirrorButton"; width: panel.buttonWidth; text: "Mirror"
                         onClicked: view.mirror() }
                Button { objectName: "flipButton"; width: panel.buttonWidth; text: "Flip"
                         onClicked: view.flip() }
            }

            Row {
                id: cropTools
                visible: view.mode === "crop"
                spacing: Units.gu(1)
                Repeater {
                    model: [{ key: "free", label: "Free" }, { key: "square", label: "Square" },
                            { key: "original", label: "Original" }]
                    Button {
                        objectName: "crop_" + modelData.key
                        width: panel.buttonWidth
                        text: modelData.label
                        highlighted: view.cropShape === modelData.key
                        onClicked: view.setCropShape(modelData.key)
                    }
                }
                Button {
                    objectName: "cropResetButton"
                    width: panel.buttonWidth
                    text: "Uncrop"
                    enabled: Edit.isCropped(view.edit)
                    onClicked: { view.cropShape = "free"; view.setCrop(Edit.fullCrop()); }
                }
            }

            Column {
                id: adjustTools
                visible: view.mode === "adjust"
                anchors.left: parent.left
                anchors.right: parent.right
                Repeater {
                    model: [{ key: "brightness", label: "Brightness" }, { key: "contrast", label: "Contrast" },
                            { key: "saturation", label: "Colour" }]
                    Item {
                        width: adjustTools.width
                        height: slider.implicitHeight
                        Label {
                            id: sliderLabel
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: Units.gu(11)
                            text: modelData.label
                            color: "white"
                            elide: Text.ElideRight
                        }
                        Slider {
                            id: slider
                            objectName: "slider_" + modelData.key
                            anchors.left: sliderLabel.right
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            from: -1
                            to: 1
                            value: view.edit[modelData.key]
                            onMoved: view.setAdjust(modelData.key, Math.round(value * 100) / 100)
                        }
                    }
                }
            }

            ListView {
                id: effectTools
                objectName: "effectList"
                visible: view.mode === "effects"
                anchors.left: parent.left
                anchors.right: parent.right
                height: Units.gu(11)
                orientation: ListView.Horizontal
                spacing: Units.gu(1)
                clip: true
                model: Edit.effects
                delegate: MouseArea {
                    objectName: "effect_" + modelData.key
                    width: Units.gu(9)
                    height: effectTools.height
                    onClicked: view.setEffect(modelData.key)

                    Rectangle {
                        id: cell
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Units.gu(8)
                        height: width
                        color: "#202020"
                        border.color: view.edit.effect === modelData.key ? "white" : "transparent"
                        border.width: Units.gu(0.3)
                        // Only the effect, on the picture as it is turned.
                        EditStage {
                            readonly property var shape: Edit.turnedSize(pictureWidth, pictureHeight, view.edit.turns)
                            readonly property real fit: shape[0] > 0 ? (cell.width - Units.gu(0.8))
                                                                       / Math.max(shape[0], shape[1]) : 0
                            anchors.centerIn: parent
                            width: Math.round(shape[0] * fit)
                            height: Math.round(shape[1] * fit)
                            source: view.isOpen && view.mode === "effects" ? view.source : ""
                            maxSize: Units.gu(16)
                            edit: ({ turns: view.edit.turns, mirrored: view.edit.mirrored, crop: Edit.fullCrop(),
                                     effect: modelData.key, brightness: 0, contrast: 0, saturation: 0 })
                        }
                    }
                    Label {
                        anchors.top: cell.bottom
                        anchors.topMargin: Units.gu(0.5)
                        anchors.left: parent.left
                        anchors.right: parent.right
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData.label
                        color: "white"
                        elide: Text.ElideRight
                        font.pixelSize: FontUtils.sizeToPixels("small")
                    }
                }
            }
        }

        // The four sets of tools.
        Row {
            id: modeBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Units.gu(6)
            Repeater {
                model: [{ key: "rotate", label: "Rotate" }, { key: "crop", label: "Crop" },
                        { key: "adjust", label: "Adjust" }, { key: "effects", label: "Effects" }]
                MouseArea {
                    objectName: "mode_" + modelData.key
                    width: modeBar.width / 4
                    height: modeBar.height
                    onClicked: view.mode = modelData.key
                    Label {
                        anchors.centerIn: parent
                        text: modelData.label
                        color: view.mode === modelData.key ? "white" : "#9a9a9a"
                        font.bold: view.mode === modelData.key
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width * 0.6
                        height: Units.gu(0.3)
                        color: "white"
                        visible: view.mode === modelData.key
                    }
                }
            }
        }
    }

    // --- the copy -----------------------------------------------------------------

    // Drawn at the picture's size where it is not seen: inside an item of
    // one pixel that cuts off what is in it.
    Item {
        width: 1
        height: 1
        clip: true

        Loader {
            id: saver
            objectName: "editSaver"
            property string path: ""
            active: view.saving
            sourceComponent: Item {
                id: copy
                readonly property var rect: Edit.outputRect(view.edit, big.pictureWidth, big.pictureHeight)
                readonly property var whole: Edit.turnedSize(big.pictureWidth, big.pictureHeight, view.edit.turns)
                width: rect[2]
                height: rect[3]
                clip: true

                EditStage {
                    id: big
                    x: -copy.rect[0]
                    y: -copy.rect[1]
                    width: copy.whole[0]
                    height: copy.whole[1]
                    source: view.source
                    maxSize: view.maxSize
                    cache: false
                    edit: view.edit
                    onStatusChanged: {
                        if (status === Image.Ready)
                            Qt.callLater(copy.write);
                        else if (status === Image.Error)
                            view._finished(false, "");
                    }
                }

                function write() {
                    var path = saver.path;
                    var asked = copy.grabToImage(function(result) {
                        view._finished(result.saveToFile(path), path);
                    }, Qt.size(copy.width, copy.height));
                    if (!asked)
                        view._finished(false, "");
                }
            }
        }
    }
}
