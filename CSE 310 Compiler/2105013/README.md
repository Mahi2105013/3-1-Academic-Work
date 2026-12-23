# C-subset to 8086 compiler

This project is a small compiler for a subset of C. Given a source file, it
checks that the program is correctly written, reports any lexical, syntax or
type errors with their line numbers, and, for an error-free program, translates
it into 8086 assembly code that can be run in emu8086, together with an
optimized version of that assembly code.

## Requirements

- Java (JDK 11 or newer)
- ANTLR 4.13.2: `antlr-4.13.2-complete.jar` in `/usr/local/lib/`
  (otherwise, change that path in `java/run-script.sh`)

## How to run

From the `java/` folder:

```bash
./run-script.sh
```

This builds the symbol table and the peephole optimizer, generates the lexer
and parser from the grammars, compiles everything, and compiles
`input/test1_i.c`. To compile another file, change `input/test1_i.c` in this
line of `run-script.sh`:

```bash
java -cp .:/usr/local/lib/antlr-4.13.2-complete.jar Main input/test1_i.c
```

The results are written into `java/output/`:

| File                 | Contents                                       |
|----------------------|------------------------------------------------|
| `lexerLog.txt`       | the tokens found                               |
| `parserLog.txt`      | the grammar rules matched, and symbol tables   |
| `errorLog.txt`       | the errors, with their line numbers            |
| `code.asm`           | the 8086 assembly code                         |
| `optimized_code.asm` | the same code after peephole optimization      |

## Test files

- `java/input/`: programs for code generation. `emu8086_output.txt` lists
  what each one should print when its `code.asm` is run in emu8086.
- `java/sample_io/`: programs for parsing and error checking. For each
  `inputN.txt`, `logN.txt` is the expected `parserLog.txt` and `errorN.txt`
  the expected `errorLog.txt`. To try one, replace the input file in the
  `Main` line of `run-script.sh` with, for example, `sample_io/input2.txt`.

## Cleaning up

To delete the generated files and the `output/` folder:

```bash
./clean-script.sh
```
