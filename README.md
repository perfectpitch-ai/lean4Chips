# PPTV2L

PPTV2L 是由 PPT 公司支持的 Verilog to Lean 形式化验证 Verilog / SystemVerilog 代码的工具。它可以将 Verilog / SystemVerilog 代码翻译为 Lean 4 形式以进行形式化验证。

## 规范与项目导航

- PPTV2L 处于开发阶段，目前面向 **Verilog-2005（`IEEE Std 1364-2005` 可综合 RTL 子集）** 与 **Lean 4 稳定版（`v4.37.0`）**。
- 智能体与开发者协作总入口请阅读 [`./AGENTS.md`](./AGENTS.md)，现行分阶段研发计划见 [`./plans.md`](./plans.md)。

---

## 本机开发环境部署步骤（Ubuntu Linux / 无 `sudo` 用户态部署）

以下为本机（Ubuntu `aarch64`；若为 `x86_64` 仅需将第 1 步安装脚本文件名中的 `aarch64` 替换为 `x86_64`）已完成配置并实测通过的完整环境部署流程。

### 1. 部署 Miniconda 与 Python 3.10 环境（`pptv2l`）

安装 Miniconda3 至 `~/miniconda3`，切换为纯开源 `conda-forge` 软件源（避免商业默认源限制并获得完整 `aarch64` 包支持），创建 `pptv2l` 环境并预装常用基础库及用于构建 `iverilog` 的编译工具链：

```bash
mkdir -p ~/.local/bin /tmp/pptv2l_setup

# 1. 下载并静默安装 Miniconda3 (Linux-aarch64)
curl -fsSL https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-aarch64.sh \
  -o /tmp/pptv2l_setup/miniconda.sh
bash /tmp/pptv2l_setup/miniconda.sh -b -p "$HOME/miniconda3"
rm -f /tmp/pptv2l_setup/miniconda.sh

# 2. 配置 conda-forge 严格源并初始化 bash
rm -f "$HOME/miniconda3/.condarc"
"$HOME/miniconda3/bin/conda" config --system --add channels conda-forge
"$HOME/miniconda3/bin/conda" config --system --set channel_priority strict
cat > "$HOME/.condarc" << 'EOF'
channels:
  - conda-forge
  - nodefaults
channel_priority: strict
auto_activate_base: false
EOF
"$HOME/miniconda3/bin/conda" init bash

# 3. 创建 Python 3.10 环境 `pptv2l`（含基础 Python 库与 C/C++ 构建依赖）
"$HOME/miniconda3/bin/conda" create -y --override-channels -c conda-forge -n pptv2l \
  python=3.10 pip pytest pyyaml jinja2 lark rich numpy requests \
  c-compiler cxx-compiler make autoconf bison flex gperf zlib
```

日常使用 Python 环境可通过 `conda activate pptv2l` 激活（或直接调用 `~/miniconda3/envs/pptv2l/bin/python`）。

### 2. 编译部署 `iverilog`（Icarus Verilog `v12.0` 稳定版）

利用 `pptv2l` 环境中的编译链将官方 `iverilog v12_0` 编译安装至 `~/.local`（自动嵌入 RPATH，无需额外设置 `LD_LIBRARY_PATH`）：

```bash
git clone --depth 1 --branch v12_0 https://github.com/steveicarus/iverilog.git /tmp/pptv2l_setup/iverilog
(
  export PATH="$HOME/miniconda3/envs/pptv2l/bin:$PATH"
  cd /tmp/pptv2l_setup/iverilog
  sh autoconf.sh
  ./configure --prefix="$HOME/.local"
  make -j"$(nproc)"
  make install
)
rm -rf /tmp/pptv2l_setup
```

### 3. 部署 Lean 4 工具链（`elan` + `Lean 4.37.0` + `Lake`）

通过官方版本管理器 `elan` 安装并默认锁定稳定版 `leanprover/lean4:v4.37.0`：

```bash
curl -fsSL https://elan.lean-lang.org/elan-init.sh | \
  sh -s -- -y --default-toolchain leanprover/lean4:v4.37.0
```

### 4. 配置 `PATH` 与环境自检

确保 `~/.local/bin` 与 `~/.elan/bin` 已加入 `~/.bashrc`：

```bash
grep -q '\.local/bin' ~/.bashrc || \
  echo 'export PATH="$HOME/.local/bin:$HOME/.elan/bin:$PATH"' >> ~/.bashrc
export PATH="$HOME/.local/bin:$HOME/.elan/bin:$PATH"
```

执行以下命令验证三套组件工作正常：

```bash
~/miniconda3/envs/pptv2l/bin/python --version   # Python 3.10.x
iverilog -V | head -n 1                         # Icarus Verilog version 12.0 (stable)
lean --version                                  # Lean (version 4.37.0, ...)
lake --version                                  # Lake version 5.0.0 ...
```
