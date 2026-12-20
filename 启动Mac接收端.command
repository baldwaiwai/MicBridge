#!/bin/zsh

cd "$(dirname "$0")/MacReceiver" || exit 1

BUILD_DIR="$PWD/.build/direct"
mkdir -p "$BUILD_DIR"

if ! swiftc -O Sources/MicBridgeReceiver/main.swift -o "$BUILD_DIR/MicBridgeReceiver"; then
    echo
    echo "编译失败。请检查上方错误信息，并按任意键关闭窗口。"
    read -n 1 -s
    exit 1
fi

if ! "$BUILD_DIR/MicBridgeReceiver"; then
    echo
    echo "启动失败。请检查上方错误信息，并按任意键关闭窗口。"
    read -n 1 -s
    exit 1
fi
