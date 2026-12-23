#!/bin/bash
# Removes everything the build and the compiler have generated.
cd "$(dirname "$0")"
rm -rf build output
