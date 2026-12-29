# HDRP Mask Map Builder

A small Windows desktop utility for creating Unity HDRP Mask Maps from grayscale textures. Built with C# and Windows Forms.

## Features

- Drag and drop textures or browse for Metallic, Ambient Occlusion and Roughness.
- Preview all inputs and the packed output, with RGB and Alpha/Smoothness modes.
- All inputs are optional; missing textures use constant channel values.
- Generate a lossless RGBA PNG, with automatic naming based on the first usable input filename.
- Drag the generated file into File Explorer or use Save As.
- Image dimensions follow the first supplied texture; provided images must match in size. With no inputs, the result is 1024 × 1024.

## Channel mapping

| Channel | Value | Default if omitted |
|---|---|---|
| Red | Metallic | 0 |
| Green | Ambient Occlusion | 255 |
| Blue | Detail Mask | 255 |
| Alpha | Smoothness = 255 − Roughness | 128 |

For example, `Concrete_Wall_Metallic.png`, `Concrete_Wall_AO.png` and `Concrete_Wall_Roughness.png` produce `Concrete_Wall_MaskMap.png`.

## Build and run

Install the .NET 8 SDK on Windows. No external NuGet packages are required.

From the repository root:

```powershell
dotnet run --project src/HDRP_Mask_Map_Builder.csproj
```

To publish a self-contained Windows x64 executable:

```powershell
./build.ps1
```

Alternatively:

```powershell
dotnet publish src/HDRP_Mask_Map_Builder.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -o dist
```

The published executable is written to `dist/HDRP_Mask_Map_Builder.exe`. It bundles the .NET runtime; end users do not need to install the SDK. The included GitHub Actions workflow publishes a downloadable build artifact on each push or pull request.

## Using the output in Unity HDRP

1. Import the PNG into the Unity Project window.
2. Select the texture, set Texture Type to Default, turn off sRGB (Color Texture), and keep Alpha Source set to Input Texture Alpha.
3. Click Apply, then assign the image to the Mask Map slot of an HDRP/Lit material.
4. Set Metallic, Ambient Occlusion and Smoothness remapping to suit your material. Height or displacement maps are separate.

## Project structure

```text
src/
  HDRP_Mask_Map_Builder.csproj
  Program.cs
  MaskMapBuilder.cs
legacy/
  ui.ps1
  make_exe.py
.github/workflows/build.yml
build.ps1
README.md
.gitignore
```

The C# source is extracted from the existing v4 utility and is the recommended starting point for further development. The small previously distributed EXE was created using the original two legacy source files, which are included for reproducibility. That alternative uses Windows PowerShell 5.1 to host the same WinForms C# code. To rebuild it on a Linux x86-64 machine with Python 3 and GNU binutils installed, run `cd legacy && python3 make_exe.py`. It outputs the original-style executable in `legacy/dist/`. For GitHub releases, prefer the standard .NET build above.

## Manual verification on Windows

- Generate with all three textures, each individual texture, and no textures.
- Check that the output alpha equals inverted roughness, using known black and white maps.
- Verify that differing input dimensions display an error.
- Verify previews, Clear, Save As, output naming, and drag and drop to a folder.
- Import the resulting PNG into Unity and check the material channels.

The legacy executable has been structurally verified and rebuilt; Windows GUI behavior and the standard .NET build require testing on Windows.

## License

No license has been selected. The repository owner can choose an appropriate license before publishing or accepting contributions.
