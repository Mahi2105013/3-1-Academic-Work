#!/bin/bash
# Builds the compiler and compiles one C file, then optimizes the assembly.
#   usage: ./run-script.sh [input file]        (default: input/test1_i.c)
# Set ANTLR_JAR if ANTLR is not installed at the path below.
set -e
cd "$(dirname "$0")"

ANTLR_JAR="${ANTLR_JAR:-/usr/local/lib/antlr-4.13.2-complete.jar}"
INPUT="${1:-input/test1_i.c}"
case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) SEP=";" ;;     # Java on Windows
    *)                    SEP=":" ;;
esac
CLASSPATH="build${SEP}${ANTLR_JAR}"

rm -rf build output
mkdir build

# generate the lexer and the parser, then compile everything into build/
java -cp "$ANTLR_JAR" org.antlr.v4.Tool -Xexact-output-dir -o build src/C2105013Lexer.g4 src/C2105013Parser.g4
javac -nowarn -cp "$CLASSPATH" -d build build/*.java src/*.java

# compile the input file (results in output/), then optimize its assembly
java -cp "$CLASSPATH" Main "$INPUT"
java -cp build PeepholeOptimizer output/code.asm output/optimized_code.asm
