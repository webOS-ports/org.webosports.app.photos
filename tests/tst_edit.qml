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
import QtTest

import "../qml/js/Edit.js" as Edit

/*
 * qml/js/Edit.js: turning, mirroring and flipping with the crop moving
 * along, the crop dragged, the effects and sliders together, the size of
 * the copy and its name. tst_ui draws and saves copies and looks at their
 * pixels.
 */
TestCase {
    name: "Edit"

    function crop(x, y, w, h) {
        return { x: x, y: y, w: w, h: h };
    }

    function fuzzyRect(actual, expected, msg) {
        fuzzyCompare(actual.x, expected.x, 1e-9, msg + " x");
        fuzzyCompare(actual.y, expected.y, 1e-9, msg + " y");
        fuzzyCompare(actual.w, expected.w, 1e-9, msg + " w");
        fuzzyCompare(actual.h, expected.h, 1e-9, msg + " h");
    }

    function test_new() {
        var e = Edit.newEdit();
        verify(!Edit.changed(e));
        verify(Edit.plain(e));
        verify(!Edit.isCropped(e));
        compare(e.turns, 0);
        verify(!e.mirrored);
    }

    function test_turn() {
        var e = Edit.set(Edit.newEdit(), "crop", crop(0.1, 0.2, 0.3, 0.4));
        var r = Edit.turn(e, 1);
        compare(r.turns, 1);
        fuzzyRect(r.crop, crop(0.4, 0.1, 0.4, 0.3), "clockwise");
        var l = Edit.turn(e, -1);
        compare(l.turns, 3);
        fuzzyRect(l.crop, crop(0.2, 0.6, 0.4, 0.3), "anticlockwise");
        // Back where it was.
        fuzzyRect(Edit.turn(r, -1).crop, e.crop, "there and back");
        var four = Edit.turn(Edit.turn(Edit.turn(r, 1), 1), 1);
        compare(four.turns, 0);
        fuzzyRect(four.crop, e.crop, "four times");
        verify(Edit.changed(r));
        compare(e.turns, 0, "the edit given is not changed");
    }

    function test_mirrorFlip() {
        var e = Edit.set(Edit.newEdit(), "crop", crop(0.1, 0.2, 0.3, 0.4));
        var m = Edit.mirror(e);
        verify(m.mirrored);
        fuzzyRect(m.crop, crop(0.6, 0.2, 0.3, 0.4), "mirrored");
        var f = Edit.flip(e);
        verify(f.mirrored);
        compare(f.turns, 2, "a flip is a mirror and half a turn");
        fuzzyRect(f.crop, crop(0.1, 0.4, 0.3, 0.4), "flipped");
        // Twice is nothing.
        var mm = Edit.mirror(m);
        verify(!mm.mirrored);
        compare(mm.turns, 0);
        var ff = Edit.flip(f);
        verify(!ff.mirrored);
        compare(ff.turns, 0);
        // Mirrored after a turn: the picture mirrored, turned the other way.
        var tm = Edit.mirror(Edit.turn(Edit.newEdit(), 1));
        compare(tm.turns, 3);
        verify(tm.mirrored);
        var tf = Edit.flip(Edit.turn(Edit.newEdit(), 1));
        compare(tf.turns, 1);
        verify(tf.mirrored);
    }

    function test_turnedSize() {
        compare(Edit.turnedSize(200, 100, 0), [200, 100]);
        compare(Edit.turnedSize(200, 100, 1), [100, 200]);
        compare(Edit.turnedSize(200, 100, 2), [200, 100]);
        compare(Edit.turnedSize(200, 100, 3), [100, 200]);
    }

    function test_look() {
        var e = Edit.newEdit();
        verify(Edit.plain(e));
        e = Edit.set(e, "effect", "bw");
        verify(!Edit.plain(e));
        compare(Edit.look(e).saturation, -1);
        // A slider on top of the effect, kept within MultiEffect's range.
        e = Edit.set(e, "saturation", -0.5);
        compare(Edit.look(e).saturation, -1);
        e = Edit.set(Edit.set(e, "effect", "vivid"), "saturation", 0.8);
        compare(Edit.look(e).saturation, 1);
        e = Edit.set(Edit.newEdit(), "brightness", 0.25);
        compare(Edit.look(e).brightness, 0.25);
        verify(Edit.changed(e));
        compare(Edit.effect("nothing such").key, "none");
        var sepia = Edit.look(Edit.set(Edit.newEdit(), "effect", "sepia"));
        verify(sepia.colorization > 0);
        compare(sepia.color, "#e0b583");
        // Every effect but Original does something.
        for (var i = 1; i < Edit.effects.length; i++)
            verify(!Edit.plain(Edit.set(Edit.newEdit(), "effect", Edit.effects[i].key)), Edit.effects[i].key);
    }

    function test_dragCrop() {
        var r = { x: 0, y: 0, w: 200, h: 100 };
        // A corner in: the opposite one stays.
        compare(Edit.dragCrop(r, "br", -50, -20, 0, 200, 100, 10), { x: 0, y: 0, w: 150, h: 80 });
        compare(Edit.dragCrop(r, "tl", 50, 20, 0, 200, 100, 10), { x: 50, y: 20, w: 150, h: 80 });
        compare(Edit.dragCrop(r, "tr", -30, 10, 0, 200, 100, 10), { x: 0, y: 10, w: 170, h: 90 });
        compare(Edit.dragCrop(r, "bl", 30, -10, 0, 200, 100, 10), { x: 30, y: 0, w: 170, h: 90 });
        // Not past the picture, not smaller than min.
        compare(Edit.dragCrop(r, "br", 100, 100, 0, 200, 100, 10), r);
        compare(Edit.dragCrop(r, "br", -500, -500, 0, 200, 100, 10), { x: 0, y: 0, w: 10, h: 10 });
        compare(Edit.dragCrop(r, "tl", 500, 500, 0, 200, 100, 10), { x: 190, y: 90, w: 10, h: 10 });
        // Moved, inside the picture.
        var small = { x: 50, y: 20, w: 100, h: 50 };
        compare(Edit.dragCrop(small, "move", 30, 10, 0, 200, 100, 10), { x: 80, y: 30, w: 100, h: 50 });
        compare(Edit.dragCrop(small, "move", 500, -500, 0, 200, 100, 10), { x: 100, y: 0, w: 100, h: 50 });
        // A square stays square, as large as the finger asks, within the room.
        var sq = Edit.dragCrop({ x: 0, y: 0, w: 50, h: 50 }, "br", 30, 5, 1, 200, 100, 10);
        compare(sq, { x: 0, y: 0, w: 80, h: 80 });
        sq = Edit.dragCrop({ x: 0, y: 0, w: 50, h: 50 }, "br", 300, 5, 1, 200, 100, 10);
        compare(sq, { x: 0, y: 0, w: 100, h: 100 }, "the picture's height is the most");
        sq = Edit.dragCrop({ x: 100, y: 50, w: 50, h: 50 }, "tl", -300, -300, 1, 200, 100, 10);
        compare(sq, { x: 50, y: 0, w: 100, h: 100 }, "up and left, from the corner that stays");
        sq = Edit.dragCrop({ x: 0, y: 0, w: 50, h: 50 }, "br", -100, -100, 1, 200, 100, 10);
        compare(sq, { x: 0, y: 0, w: 10, h: 10 });
    }

    function test_centredCrop() {
        fuzzyRect(Edit.centredCrop(1, 200, 100), crop(0.25, 0, 0.5, 1), "square of a wide picture");
        fuzzyRect(Edit.centredCrop(1, 100, 200), crop(0, 0.25, 1, 0.5), "square of a tall picture");
        fuzzyRect(Edit.centredCrop(2, 200, 100), crop(0, 0, 1, 1), "its own shape");
        fuzzyRect(Edit.centredCrop(0, 200, 100), crop(0, 0, 1, 1), "any shape");
        fuzzyRect(Edit.centredCrop(1, 0, 0), crop(0, 0, 1, 1), "nothing loaded");
    }

    function test_outputRect() {
        var e = Edit.newEdit();
        compare(Edit.outputRect(e, 200, 100), [0, 0, 200, 100]);
        compare(Edit.outputRect(Edit.turn(e, 1), 200, 100), [0, 0, 100, 200]);
        e = Edit.set(e, "crop", crop(0.5, 0, 0.5, 0.5));
        compare(Edit.outputRect(e, 200, 100), [100, 0, 100, 50]);
        // Turned: the crop is of what is shown.
        compare(Edit.outputRect(Edit.turn(e, 1), 200, 100), [50, 100, 50, 100]);
        // Rounded, never past the picture nor less than a pixel.
        compare(Edit.outputRect(Edit.set(e, "crop", crop(0.333, 0.333, 0.667, 0.667)), 200, 100), [67, 33, 133, 67]);
        compare(Edit.outputRect(Edit.set(e, "crop", crop(0.999, 0, 0.0001, 1)), 200, 100), [200, 0, 1, 100]);
    }

    function test_editedPath() {
        var d = new Date(2026, 11, 3, 4, 5, 6);
        compare(Edit.editedPath("/media/internal/DCIM/IMG_1.jpg", d), "/media/internal/DCIM/IMG_1_edited_20261203_040506.jpg");
        compare(Edit.editedPath("/a/b.JPEG", d), "/a/b_edited_20261203_040506.jpg");
        compare(Edit.editedPath("/a/shot.png", d), "/a/shot_edited_20261203_040506.png");
        compare(Edit.editedPath("/a/anim.gif", d), "/a/anim_edited_20261203_040506.jpg", "Qt writes no GIF");
        compare(Edit.editedPath("/a/b.c/noext", d), "/a/b.c/noext_edited_20261203_040506.jpg");
        compare(Edit.editedPath("/a/.hidden", d), "/a/.hidden_edited_20261203_040506.jpg");
    }

    function test_canEdit() {
        verify(Edit.canEdit({ mediaType: "image", path: "/a.jpg", type: "local", accountId: "" }));
        verify(!Edit.canEdit({ mediaType: "video", path: "/a.mp4", type: "local" }));
        verify(!Edit.canEdit({ mediaType: "image", path: "" }));
        verify(!Edit.canEdit({ mediaType: "image", path: "/c.jpg", accountId: "a1", type: "com.palm.dropbox" }));
        verify(!Edit.canEdit({ mediaType: "image", path: "/c.jpg", original: "remote" }));
        verify(!Edit.canEdit(null));
    }
}
