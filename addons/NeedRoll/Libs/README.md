# Embedded libraries

LibStub, CallbackHandler-1.0, LibDataBroker-1.1 and LibDBIcon-1.0 are copied
unchanged from other addons' embedded copies (the highest versions installed
on 2026-11-18). NeedRoll uses them for its minimap button
(UI/MinimapButton.lua), so minimap addons such as SexyMap, HidingBar and
ElvUI manage it like any other addon's button.

LibDeflate is copied unchanged from its upstream release
(github.com/SafeteeWoW/LibDeflate, tag 1.0.2-release, 2026-12-04), not
from another addon. NeedRoll uses it to unpack Nova Instance Tracker's
reset messages (Core/RunResets.lua).

| Library | Version (LibStub minor) | Licence |
|---|---|---|
| LibStub | 2 | Public domain (see its header) |
| CallbackHandler-1.0 | 8 | Ace3's BSD-style licence, `CallbackHandler-1.0/LICENSE.txt` |
| LibDataBroker-1.1 | 4 | Published freely for embedding by its author, tekkub (github.com/tekkub/libdatabroker-1-1); no licence file ships with it |
| LibDBIcon-1.0 | 57 | Ace3's BSD-style licence, `LibDBIcon-1.0/LICENSE.txt` (the text on its CurseForge licence page, curseforge.com/wow/addons/libdbicon-1-0/license; the copies embedded in other addons leave it out) |
| LibDeflate | 3 (release 1.0.2) | zlib licence, `LibDeflate/LICENSE.txt` |

Update a library by copying a newer release over its file and changing the
version here; never edit the library files themselves.
