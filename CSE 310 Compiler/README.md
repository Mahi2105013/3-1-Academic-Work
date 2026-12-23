# C-subset to 8086 compiler

This project is a small compiler for a subset of C. Given a source file, it
checks that the program is correctly written, reports any lexical, syntax or
type errors with their line numbers, and, for an error-free program, translates
it into 8086 assembly code that can be run in emu8086, together with an
optimized version of that assembly code.

## Requirements

- Java (JDK 11 or newer)
- ANTLR 4.13.2: `antlr-4.13.2-complete.jar` in `/usr/local/lib/`
  (or set the `ANTLR_JAR` environment variable to its location)

## How to run

```bash
./run-script.sh                       # compiles input/test1_i.c
./run-script.sh input/test3_i.c       # compiles another file
```

The script generates the lexer and parser from the grammars, compiles
everything into `build/`, compiles the given file, and optimizes the assembly.
The results are written into `output/`:

| File                 | Contents                                       |
|----------------------|------------------------------------------------|
| `lexerLog.txt`       | the tokens found                               |
| `parserLog.txt`      | the grammar rules matched, and symbol tables   |
| `errorLog.txt`       | the errors, with their line numbers            |
| `code.asm`           | the 8086 assembly code                         |
| `optimized_code.asm` | the same code after peephole optimization      |

## Project layout

- `src/`: the lexer and parser grammars (ANTLR), `Main.java`, the symbol table
  and the peephole optimizer.
- `input/`: programs for code generation. `emu8086_output.txt` lists what each
  one should print when its `code.asm` is run in emu8086.
- `sample_io/`: programs for parsing and error checking. For each
  `inputN.txt`, `logN.txt` is the expected `parserLog.txt` and `errorN.txt`
  the expected `errorLog.txt`. To try one, run for example
  `./run-script.sh sample_io/input2.txt`.

## Cleaning up

To delete `build/` and `output/`:

```bash
./clean-script.sh
```
