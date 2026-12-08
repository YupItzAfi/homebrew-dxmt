class Dxmt < Formula
  desc "Metal-based implementation of D3D11 and D3D10 for macOS / Wine"
  homepage "https://github.com/3Shain/dxmt"
  url "https://github.com/3Shain/dxmt.git",
    tag:      "v0.81",
    revision: "ca4f7fb1865e8b5bf4e09026ed1763898b2e6709"
  license "LGPL-2.1-or-later"
  head "https://github.com/3Shain/dxmt.git", branch: "main"

  keg_only "wine DLLs/SO's shouldn't be in Homebrew prefix"

  option "with-nvapi", "Enable NVAPI support"
  option "with-nvngx", "Enable NVNGX support"
  option "with-d3d12", "Enable the experimental D3D12 backend"
  option "with-native-dlls", "Build native DLLs instead of Wine builtin DLLs"
  option "with-dxmt-debug", "Enable debug layers"
  option "with-dxmt-native", "Compile DXMT Native instead of Wine DLLs"

  depends_on "llvm@15" => :build
  depends_on "meson" => :build
  depends_on "mingw-w64" => :build
  depends_on "ninja" => :build
  depends_on xcode: :build
  depends_on macos: :sonoma

  resource "wine@8" do
    url "https://github.com/3Shain/wine/releases/download/v8.16-3shain/wine.tar.gz"
    sha256 "289c7f19e270a3d3d0a6fdb07691b176c70a0795f6811e5255cba82425de4f10"
  end

  def install
    if DevelopmentTools.clang_build_version <= 1500
      # Residency Set is not supported until Xcode 16.1
      odie "Required features not supported by compiler! Please upgrade to Xcode 16.1 and macOS 14.5 or later"
    end

    (buildpath/"toolchains/wine").install resource("wine@8")
    args = [
      "-Dnative_llvm_path=#{formula_opt_prefix("llvm@15")}",
      "-Dwine_install_path=toolchains/wine",
    ]

    args << "-Denable_d3d12=#{build.with?("d3d12")}"
    args << "-Dwine_builtin_dll=#{build.without?("native-dlls")}"
    args << "-Ddxmt_debug=#{build.with?("dxmt-debug")}"
    args << "-Ddxmt_native=#{build.with?("dxmt-native")}"

    %w[32 64].each do |arch|
      if arch == "64"
        args << "-Denable_nvapi=#{build.with?("nvapi")}"
        args << "-Denable_nvngx=#{build.with?("nvngx")}"
      end

      system "meson", "setup", "--cross-file", "build-win#{arch}.txt",
                               "build_#{arch}", *args,
                               *std_meson_args(prefix: prefix/"libs/wine")
      system "meson", "install", "-C", "build_#{arch}", "--strip"
    end

    if build.with?("native-dlls")
      mkdir prefix/"libs/wine-native"
      mv prefix/"libs/wine/system32", prefix/"libs/wine-native/system32"
      mv prefix/"libs/wine/syswow64", prefix/"libs/wine-native/syswow64"
    end

    rm buildpath.glob(prefix/"**/*.a")
  end

  test do
    ENV["WINEPREFIX"] = (testpath/".wine").to_s
    fl = %w[d3d10core d3d11 dxgi]

    fl << "d3d12" if build.with?("d3d12")
    system "wineboot", "-u"

    if build.with?("native-dlls")
      cp_r prefix/"system32", WINEPREFIX/"drive_c/windows/system32"
      cp_r prefix/"syswow64", WINEPREFIX/"drive_c/windows/syswow64"
      fl.each do |d3d|
        system "wine", "reg", "add", "HKCU\\Software\\Wine\\DllOverrides",
                                        "/v", d3d.to_s, "/d", "native,builtin", "/f"
      end
    end
    # TODO: Find / make test program to use here for d3d10, d3d11 and d3d12.
  end
end
