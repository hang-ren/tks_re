# PixelFX 来源与署名

本目录的宠物特效图集使用 PixelFX for Godot 的算法离线生成。

- PixelFX for Godot 使用固定提交 `b9b6c75a965f707b1f055c79f9bf6fabbf6aef2d`。[上游仓库](https://github.com/norvancc/pixelfx-godot)
- 原版 PixelFX 使用版本 0.3.0，固定提交 `a84159688af3ca37a4be05a0d422b94451b2e24e`。[原版仓库](https://github.com/patch-gg/pixelfx)
- Original PixelFX Copyright (c) 2026 Patch and Copyright (c) 2026 Hugo Duprez，采用 MIT License。
- Godot port Copyright (c) 2026 norvancc and PixelFX for Godot contributors，采用 MIT License。
- Hugo Duprez / Sprite Fusion 的开源像素 VFX 为上游 `sim.js` 和相关效果的来源。[像素 VFX 项目](https://www.spritefusion.com/pixel-art-vfx)
- 上游部分动作系统来自 Hollow Crown，Copyright (c) 2026 rehan-remade，采用 MIT License。[Hollow Crown 仓库](https://github.com/rehan-remade/hollow-crown)

MIT 的完整版权和许可文本保留在同目录 `LICENSE`。本项目的图集组合、参数、蛛网与羽翼几何由 `tools/art/build_pet_pixelfx.gd` 定义。`pixelfx_manifest.json` 逐项记录所用生成器。

上游粒子衰减数学使用 fdlibm / V8 的有界正数幂实现。相关原始许可如下。

```text
Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.

Developed at SunSoft, a Sun Microsystems, Inc. business.
Permission to use, copy, modify, and distribute this
software is freely granted, provided that this notice
is preserved.

The original source code covered by the above license has been
modified significantly by Google Inc.
Copyright 2016 the V8 project authors. All rights reserved.

Copyright 2014, the V8 project authors. All rights reserved.
Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met.

* Redistributions of source code must retain the above copyright
  notice, this list of conditions and the following disclaimer.
* Redistributions in binary form must reproduce the above
  copyright notice, this list of conditions and the following
  disclaimer in the documentation and/or other materials provided
  with the distribution.
* Neither the name of Google Inc. nor the names of its
  contributors may be used to endorse or promote products derived
  from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
"AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
