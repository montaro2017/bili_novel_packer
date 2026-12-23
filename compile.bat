@echo off
del build /q /s /f
rd build /q /s
mkdir build
dart compile exe bin/cli.dart -o ./build/bili_novel_packer-0.3.0-alpha-cli.exe || exit /b 1
dart compile exe bin/tui.dart -o ./build/bili_novel_packer-0.3.0-alpha-tui.exe || exit /b 1
