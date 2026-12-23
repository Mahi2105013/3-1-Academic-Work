parser grammar C2105013Parser;

options {
    tokenVocab = C2105013Lexer;
}

@header {
import java.io.BufferedWriter;
import java.io.IOException;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
}

@members {
    // =====================================================================
    //  Output files
    //  ('\n' instead of newLine(): the logs then match the reference logs
    //  byte for byte on every platform)
    // =====================================================================

    // helper to write into parserLogFile
    void writeIntoParserLogFile(String message) {
        try {
            Main.parserLogFile.write(message + "\n");
            Main.parserLogFile.flush();
        } catch (IOException e) {
            System.err.println("Parser log error: " + e.getMessage());
        }
    }

    // helper to write into Main.errorFile
    void writeIntoErrorFile(String message) {
        try {
            Main.errorFile.write(message + "\n");
            Main.errorFile.flush();
        } catch (IOException e) {
            System.err.println("Error file write error: " + e.getMessage());
        }
    }

    // helper to write into Main.assemblyLogFile
    void writeIntoAssemblyFile(String text) {
        try {
            Main.assemblyLogFile.write(text);
            Main.assemblyLogFile.flush();
        } catch (IOException e) {
            System.err.println("Assembly file write error: " + e.getMessage());
        }
    }

    // =====================================================================
    //  Parser log
    //  Every production recognised is logged as
    //      Line <n>: <production>
    //      <blank line>
    //      <text matched by the production>
    //      <blank line>
    //  The rules synthesise that text in their attribute `text` (the
    //  tokens without blanks, as in the reference logs). Semantic errors
    //  are reported in the log too, between the header and the text.
    // =====================================================================

    // The reference parser is an LR(1) parser: it stamps an entry with the
    // line of the last token it has read. That is the last token of the
    // production, except after an if-statement without else: there it has
    // read the token after the statement, to see that it is not an ELSE.
    private Token readAheadToken;

    int currentLine() {
        Token lastToken = _input.LT(-1);
        if (readAheadToken != null
                && (lastToken == null || readAheadToken.getTokenIndex() > lastToken.getTokenIndex())) {
            return readAheadToken.getLine();
        }
        return (lastToken == null) ? 1 : lastToken.getLine();
    }

    // After a syntax error, ANTLR leaves the rules that cannot go on (the
    // exception stays in their context) or inserts or deletes a token (an
    // error node in the parse tree), and goes on. A production whose input
    // holds such an error has not really been recognised, so it is not
    // logged. The lists of units and of statements recover from the error:
    // the unit or statement that holds it is discarded (see unit and
    // statement), and the list goes on as if it were not there.
    boolean productionRecognised() {
        return !containsSyntaxError(_ctx);
    }

    // a syntax error in the subtree, apart from the earlier items of a list
    // in it (each of them has been discarded if it holds one)
    static boolean containsSyntaxError(ParseTree tree) {
        for (int i = 0; i < tree.getChildCount(); i++) {
            ParseTree child = tree.getChild(i);
            if (child instanceof ErrorNode
                    || (child instanceof ParserRuleContext && ((ParserRuleContext) child).exception != null)) {
                return true;
            }
            boolean list = child instanceof ProgramContext || child instanceof StatementsContext;
            if (!list && containsSyntaxError(child)) {
                return true;
            }
        }
        return false;
    }

    void logProduction(String production) {
        if (productionRecognised()) {
            writeIntoParserLogFile("Line " + currentLine() + ": " + production + "\n");
        }
    }

    void logText(String text) {
        if (productionRecognised()) {
            writeIntoParserLogFile(text + "\n");
        }
    }

    void log(String production, String text) {
        logProduction(production);
        logText(text);
    }

    // after a compound statement: its scope table and the enclosing ones
    void logScopeTables() {
        if (productionRecognised()) {
            writeIntoParserLogFile(symbolTable.generateAllScopeTableString());
        }
    }

    // =====================================================================
    //  Errors (written into the error file and into the parser log)
    // =====================================================================

    private int semanticErrorCount = 0;

    void reportError(int line, String message) {
        String entry = "Error at line " + line + ": " + message + "\n";
        writeIntoErrorFile(entry);
        writeIntoParserLogFile(entry);
    }

    void semanticError(String message) {
        semanticErrorCount++;
        reportError(currentLine(), message);
    }

    void reportSyntaxError(int line, String message) {
        Main.syntaxErrorCount++;
        reportError(line, message);
    }

    // ANTLR reports each syntax error to this listener (installed by start)
    private final BaseErrorListener syntaxErrorListener = new BaseErrorListener() {
        @Override
        public void syntaxError(Recognizer<?, ?> recognizer, Object offendingSymbol, int line,
                                int charPositionInLine, String msg, RecognitionException e) {
            reportSyntaxError(line, "syntax error");
        }
    };

    // ANTLR's default strategy recovers from a syntax error by deleting or
    // inserting a token, or by skipping tokens up to one that can follow
    // the rule, and reports no further error until it has matched a token.
    // A Bison parser, as the reference parser is, reports none until it has
    // shifted three tokens. This strategy (installed by start) does the
    // same, so that one mistake gives one error message.
    static class SyntaxErrorStrategy extends DefaultErrorStrategy {
        private int tokensMatched = 3;      // since the last syntax error

        @Override
        public void reportMatch(Parser recognizer) {
            super.reportMatch(recognizer);
            tokensMatched++;
        }

        @Override
        public void reportError(Parser recognizer, RecognitionException e) {
            if (reportable(recognizer)) {
                super.reportError(recognizer, e);
            }
        }

        @Override
        protected void reportUnwantedToken(Parser recognizer) {
            if (reportable(recognizer)) {
                super.reportUnwantedToken(recognizer);
            }
        }

        @Override
        protected void reportMissingToken(Parser recognizer) {
            if (reportable(recognizer)) {
                super.reportMissingToken(recognizer);
            }
        }

        // the current token is the first of those that an error production
        // skips (see unexpected_tokens)
        void reportUnexpectedToken(Parser recognizer) {
            if (reportable(recognizer)) {
                recognizer.notifyErrorListeners("syntax error");
            }
        }

        // an error too close to the last one is not reported, but ANTLR
        // recovers from it in the same way
        private boolean reportable(Parser recognizer) {
            boolean reportable = tokensMatched >= 3;
            tokensMatched = 0;
            if (!reportable) {
                beginErrorCondition(recognizer);
            }
            return reportable;
        }
    }

    private final SyntaxErrorStrategy syntaxErrorStrategy = new SyntaxErrorStrategy();

    // lexical errors (unrecognised characters) are counted by the lexer
    int totalErrors() {
        return Main.lexicalErrorCount + Main.syntaxErrorCount + semanticErrorCount;
    }

    // =====================================================================
    //  Symbol table and types
    // =====================================================================

    private final SymbolTable symbolTable = new SymbolTable(30);   // 30 buckets, as in the reference logs

    // Types of expressions. ERROR_TYPE marks an expression whose error has
    // already been reported, so that no further error is reported for it.
    static final String INT_TYPE = "int";
    static final String FLOAT_TYPE = "float";
    static final String VOID_TYPE = "void";
    static final String ERROR_TYPE = "error";

    // a formal parameter of a function (name is null when it is omitted)
    static class Parameter {
        final String type;
        final String name;

        Parameter(String type, String name) {
            this.type = type;
            this.name = name;
        }
    }

    // Type of the variable declaration being parsed. declaration_list cannot
    // take it as an argument: ANTLR does not allow arguments on a
    // left-recursive rule.
    private String declarationType;

    // parameters of the function whose body is about to be parsed: they are
    // declared in the scope of the body (see openScope)
    private List<Parameter> pendingParameters = new ArrayList<>();

    // functions that have a definition (a function may be declared before)
    private final Set<String> definedFunctions = new HashSet<>();

    // the frame size (see Code generation) on entry to each open block
    private final Deque<Integer> blockFrameSizes = new ArrayDeque<>();

    // compound_statement, on entry -- the scope of a function body also holds
    // the function's parameters
    void openScope() {
        symbolTable.enterScope();
        blockFrameSizes.push(frameSize);

        int count = pendingParameters.size();
        for (int i = 0; i < count; i++) {
            Parameter parameter = pendingParameters.get(i);
            if (parameter.name == null || !symbolTable.insertIntoCurrentScope(parameter.name, "ID")) {
                continue;   // unnamed, or a repeated name (already reported)
            }
            SymbolInfo symbol = symbolTable.lookupInCurrentScope(parameter.name, false);
            symbol.setDataType(parameter.type);
            symbol.setFunctionParam(true);
            symbol.setStackOffset(4 + 2 * (count - 1 - i));
        }
        pendingParameters = new ArrayList<>();
    }

    // compound_statement, on exit -- leaves the scope and frees the block's
    // local variables
    void closeScope() {
        symbolTable.exitScope();

        int frameSizeOnEntry = blockFrameSizes.pop();
        if (frameSize > frameSizeOnEntry) {
            emit("ADD SP, " + (frameSize - frameSizeOnEntry));
            frameSize = frameSizeOnEntry;
        }
    }

    // declaration_list : declares a variable, an array if arraySize > 0
    void declareVariable(String name, int arraySize) {
        if (symbolTable.lookupInCurrentScope(name, false) != null) {
            semanticError("Multiple declaration of " + name);
            return;
        }
        if (declarationType.equals(VOID_TYPE)) {
            return;     // reported by var_declaration
        }
        symbolTable.insertIntoCurrentScope(name, "ID");
        SymbolInfo variable = symbolTable.lookupInCurrentScope(name, false);
        variable.setDataType(declarationType);
        if (arraySize > 0) {
            variable.setArray(arraySize);
        }
        allocate(variable);
    }

    // parameter_list : adds a named parameter
    void addParameter(List<Parameter> parameters, String type, String name) {
        for (Parameter parameter : parameters) {
            if (name.equals(parameter.name)) {
                semanticError("Multiple declaration of " + name + " in parameter");
                break;
            }
        }
        parameters.add(new Parameter(type, name));
    }

    void insertFunction(String returnType, String name, List<Parameter> parameters) {
        List<String> types = new ArrayList<>();
        List<String> names = new ArrayList<>();
        for (Parameter parameter : parameters) {
            types.add(parameter.type);
            names.add(parameter.name);
        }
        symbolTable.insertFunction(name, returnType, types, names, false);
    }

    // func_declaration
    void declareFunction(String returnType, String name, List<Parameter> parameters) {
        if (symbolTable.lookupInCurrentScope(name, false) != null) {
            semanticError("Multiple declaration of " + name);
        } else {
            insertFunction(returnType, name, parameters);
        }

        // the parameter names of a declaration have a scope of their own
        // (C's function prototype scope), numbered like the other scopes
        symbolTable.enterScope();
        for (Parameter parameter : parameters) {
            if (parameter.name != null) {
                symbolTable.insertIntoCurrentScope(parameter.name, "ID");
            }
        }
        symbolTable.exitScope();
    }

    // func_definition, after its header
    void beginFunctionDefinition(String returnType, String name, List<Parameter> parameters) {
        SymbolInfo previous = symbolTable.lookupInCurrentScope(name, false);
        if (previous == null) {
            insertFunction(returnType, name, parameters);
            definedFunctions.add(name);
        } else if (!previous.isFunction() || definedFunctions.contains(name)) {
            semanticError("Multiple declaration of " + name);
        } else {
            checkAgainstDeclaration(previous.getFunctionInfo(), returnType, name, parameters);
            definedFunctions.add(name);
        }

        for (int i = 0; i < parameters.size(); i++) {
            if (parameters.get(i).name == null) {
                semanticError((i + 1) + "th parameter's name not given in function definition of " + name);
            }
        }

        pendingParameters = parameters;
        emitFunctionPrologue(name, parameters.size());
    }

    void checkAgainstDeclaration(FunctionInfo declaration, String returnType, String name,
                                 List<Parameter> parameters) {
        if (!declaration.getReturnType().equals(returnType)) {
            semanticError("Return type mismatch with function declaration in function " + name);
        }
        if (declaration.getParameterCount() != parameters.size()) {
            semanticError("Total number of arguments mismatch with declaration in function " + name);
            return;
        }
        for (int i = 0; i < parameters.size(); i++) {
            if (!declaration.getParameterTypes().get(i).equals(parameters.get(i).type)) {
                semanticError((i + 1) + "th argument mismatch with declaration in function " + name);
                return;
            }
        }
    }

    // the variable a name refers to (null if there is none)
    SymbolInfo lookupVariable(String name) {
        SymbolInfo symbol = symbolTable.lookup(name);
        return (symbol == null || symbol.isFunction()) ? null : symbol;
    }

    // variable : ID (also the ID of println) -- null after an error
    SymbolInfo useVariable(String name) {
        SymbolInfo variable = lookupVariable(name);
        if (variable == null) {
            semanticError("Undeclared variable " + name);
            return null;
        }
        if (variable.isArray()) {
            semanticError("Type mismatch, " + name + " is an array");
            return null;
        }
        return variable;
    }

    // variable : ID LTHIRD expression RTHIRD -- null after an error
    SymbolInfo useArrayElement(String name, String indexType) {
        SymbolInfo array = lookupVariable(name);
        if (array == null) {
            semanticError("Undeclared variable " + name);
            return null;
        }
        if (!array.isArray()) {
            semanticError(name + " not an array");
            return null;
        }
        if (!indexType.equals(INT_TYPE)) {
            if (!indexType.equals(ERROR_TYPE)) {
                semanticError("Expression inside third brackets not an integer");
            }
            return null;
        }
        return array;
    }

    String typeOf(SymbolInfo variable) {
        return (variable == null) ? ERROR_TYPE : variable.getDataType();
    }

    // true if the operands can take part in an operation; a void operand
    // (the call of a void function) is reported
    boolean checkOperands(String... types) {
        for (String type : types) {
            if (type.equals(ERROR_TYPE)) {
                return false;
            }
        }
        for (String type : types) {
            if (type.equals(VOID_TYPE)) {
                semanticError("Void function used in expression");
                return false;
            }
        }
        return true;
    }

    String arithmeticType(String left, String right) {
        return (left.equals(FLOAT_TYPE) || right.equals(FLOAT_TYPE)) ? FLOAT_TYPE : INT_TYPE;
    }

    // term : term MULOP unary_expression
    String multiplicationType(String operator, String left, String right, Integer rightValue) {
        if (!checkOperands(left, right)) {
            return ERROR_TYPE;
        }
        if (!operator.equals("%")) {
            return arithmeticType(left, right);
        }
        if (!left.equals(INT_TYPE) || !right.equals(INT_TYPE)) {
            semanticError("Non-Integer operand on modulus operator");
            return ERROR_TYPE;
        }
        if (rightValue != null && rightValue == 0) {
            semanticError("Modulus by Zero");
            return ERROR_TYPE;
        }
        return INT_TYPE;
    }

    // a value of the type `value` may be stored in a variable of the type
    // `variable` (an int is converted to float, a float is not truncated)
    boolean assignable(String variable, String value) {
        return variable.equals(value) || (variable.equals(FLOAT_TYPE) && value.equals(INT_TYPE));
    }

    // expression : variable ASSIGNOP logic_expression
    String assignmentType(String variable, String value) {
        if (!checkOperands(variable, value)) {
            return ERROR_TYPE;
        }
        if (!assignable(variable, value)) {
            semanticError("Type Mismatch");
            return ERROR_TYPE;
        }
        return variable;
    }

    // factor : ID LPAREN argument_list RPAREN -- the arguments must agree
    // with the parameters (only the first mismatch is reported)
    String callType(String name, List<String> argumentTypes) {
        SymbolInfo function = symbolTable.lookup(name);
        if (function == null || !function.isFunction()) {
            semanticError("Undeclared function " + name);
            return ERROR_TYPE;
        }
        FunctionInfo signature = function.getFunctionInfo();
        if (signature.getParameterCount() != argumentTypes.size()) {
            semanticError("Total number of arguments mismatch in function " + name);
            return ERROR_TYPE;
        }
        for (int i = 0; i < argumentTypes.size(); i++) {
            String argument = argumentTypes.get(i);
            if (!argument.equals(ERROR_TYPE) && !assignable(signature.getParameterTypes().get(i), argument)) {
                semanticError((i + 1) + "th argument mismatch in function " + name);
                return ERROR_TYPE;
            }
        }
        return signature.getReturnType();
    }

    // floating point constants are printed with two decimals in the log
    static String formatFloat(String literal) {
        return String.format(Locale.ROOT, "%.2f", Double.parseDouble(literal));
    }

    // =====================================================================
    //  Code generation (8086 assembly, written into code.asm if the program
    //  has no errors)
    //
    //  The code works as a stack machine: the code of an expression leaves
    //  exactly one word, the value of the expression, on the stack, and the
    //  code that uses the expression pops it. Global variables are in the
    //  data segment; local variables at [BP-k] and parameters at [BP+k] in
    //  the stack frame. Arguments are pushed from left to right, so the i-th
    //  of n parameters is at [BP + 4 + 2(n-1-i)]; the callee removes them
    //  (RET 2n) and returns its value in AX.
    // =====================================================================

    private final StringBuilder dataSegment = new StringBuilder();
    private final StringBuilder codeSegment = new StringBuilder();
    private int labelCount = 0;

    private String functionName;        // function being defined
    private int functionParameterCount;
    private String returnLabel;         // its exit code
    private int frameSize;              // bytes of local variables in its frame

    String newLabel() {
        return "L" + (++labelCount);
    }

    void emit(String instruction) {
        codeSegment.append('\t').append(instruction).append('\n');
    }

    void emitLabel(String label) {
        codeSegment.append(label).append(":\n");
    }

    void emitComment(String comment) {
        codeSegment.append("\t; ").append(comment).append('\n');
    }

    // storage for a variable: a global in the data segment, a local below BP
    // (for an array, element 0 at the lowest address)
    void allocate(SymbolInfo variable) {
        int words = variable.isArray() ? variable.getArraySize() : 1;
        if (symbolTable.areWeAtTheRootScopeTable()) {
            variable.setGlobal();
            dataSegment.append('\t').append(variable.getName()).append(" DW ").append(words).append(" DUP (0000H)\n");
        } else {
            frameSize += 2 * words;
            variable.setStackOffset(frameSize);
            emit("SUB SP, " + (2 * words));
        }
    }

    // memory operand of a variable, or of an array element whose byte
    // offset is in SI
    String address(SymbolInfo variable, boolean element) {
        if (variable.isGlobal()) {
            return variable.getName() + (element ? "[SI]" : "");
        }
        if (variable.isFunctionParam()) {
            return "[BP+" + variable.getStackOffset() + "]";
        }
        return "[BP" + (element ? "+SI" : "") + "-" + variable.getStackOffset() + "]";
    }

    // the index of an array element is on the stack: its byte offset to SI
    void emitElementOffset() {
        emit("POP SI");
        emit("SHL SI, 1");
    }

    // factor : variable
    void emitLoad(SymbolInfo variable, boolean element) {
        if (variable == null) {
            return;
        }
        if (element) {
            emitElementOffset();
        }
        emit("MOV AX, " + address(variable, element));
        emit("PUSH AX");
    }

    // expression : variable ASSIGNOP logic_expression (the assigned value
    // stays on the stack as the value of the expression)
    void emitStore(SymbolInfo variable, boolean element) {
        if (variable == null) {
            return;
        }
        emit("POP AX");
        if (element) {
            emitElementOffset();
        }
        emit("MOV " + address(variable, element) + ", AX");
        emit("PUSH AX");
    }

    // factor : variable INCOP / variable DECOP (the value is the old value)
    void emitPostfix(SymbolInfo variable, boolean element, String instruction) {
        if (variable == null) {
            return;
        }
        if (element) {
            emitElementOffset();
        }
        emit("MOV AX, " + address(variable, element));
        emit("PUSH AX");
        emit(instruction + " AX");
        emit("MOV " + address(variable, element) + ", AX");
    }

    void emitConstant(String value) {
        emit("MOV AX, " + value);
        emit("PUSH AX");
    }

    // pops the right and then the left operand, pushes the result
    void emitArithmetic(String operator) {
        emit("POP BX");
        emit("POP AX");
        switch (operator) {
            case "+":
                emit("ADD AX, BX");
                break;
            case "-":
                emit("SUB AX, BX");
                break;
            case "*":
                emit("IMUL BX");            // DX:AX = AX * BX
                break;
            default:                        // "/" and "%"
                emit("CWD");                // DX:AX = AX
                emit("IDIV BX");            // AX = quotient, DX = remainder
                if (operator.equals("%")) {
                    emit("MOV AX, DX");
                }
        }
        emit("PUSH AX");
    }

    // pops the right and then the left operand, pushes 1 or 0
    void emitComparison(String operator) {
        String done = newLabel();
        emit("POP BX");
        emit("POP AX");
        emit("CMP AX, BX");
        emit("MOV AX, 1");                  // MOV leaves the flags unchanged
        emit(conditionalJump(operator) + " " + done);
        emit("MOV AX, 0");
        emitLabel(done);
        emit("PUSH AX");
    }

    String conditionalJump(String operator) {
        switch (operator) {
            case "<":  return "JL";
            case "<=": return "JLE";
            case ">":  return "JG";
            case ">=": return "JGE";
            case "==": return "JE";
            default:   return "JNE";        // "!="
        }
    }

    // pops an operand of && (||): if it is false (true), the result is
    // decided without evaluating the rest
    void emitShortCircuit(String operator, String decided) {
        emit("POP AX");
        emit("CMP AX, 0");
        emit((operator.equals("&&") ? "JE " : "JNE ") + decided);
    }

    void emitLogicalResult(String operator, String decided) {
        String done = newLabel();
        boolean and = operator.equals("&&");
        emit("MOV AX, " + (and ? 1 : 0));   // no operand decided the result
        emit("JMP " + done);
        emitLabel(decided);
        emit("MOV AX, " + (and ? 0 : 1));
        emitLabel(done);
        emit("PUSH AX");
    }

    void emitNot() {
        String done = newLabel();
        emit("POP AX");
        emit("CMP AX, 0");
        emit("MOV AX, 1");
        emit("JE " + done);
        emit("MOV AX, 0");
        emitLabel(done);
        emit("PUSH AX");
    }

    void emitNegation() {
        emit("POP AX");
        emit("NEG AX");
        emit("PUSH AX");
    }

    // the arguments are on the stack; the value returned in AX is pushed
    void emitCall(String function) {
        emit("CALL " + function);
        emit("PUSH AX");
    }

    // pops a condition and jumps if it is false (zero)
    void emitJumpIfFalse(String label) {
        emit("POP AX");
        emitJumpIfZero(label);
    }

    void emitJumpIfZero(String label) {
        emit("CMP AX, 0");
        emit("JE " + label);
    }

    void emitPrint(SymbolInfo variable) {
        if (variable == null) {
            return;
        }
        emit("MOV AX, " + address(variable, false));
        emit("CALL print_output");
        emit("CALL new_line");
    }

    // the returned value goes to AX
    void emitReturn() {
        emit("POP AX");
        emit("JMP " + returnLabel);
    }

    void emitFunctionPrologue(String name, int parameterCount) {
        functionName = name;
        functionParameterCount = parameterCount;
        returnLabel = newLabel();
        frameSize = 0;

        codeSegment.append(name).append(" PROC\n");
        if (name.equals("main")) {
            emit("MOV AX, @DATA");
            emit("MOV DS, AX");
        }
        emit("PUSH BP");
        emit("MOV BP, SP");
    }

    // func_definition, after its body
    void endFunctionDefinition() {
        emitLabel(returnLabel);
        emit("MOV SP, BP");
        emit("POP BP");
        if (functionName.equals("main")) {
            emit("MOV AH, 4CH");            // terminate the program (DOS)
            emit("INT 21H");
        } else {
            emit(functionParameterCount == 0 ? "RET" : "RET " + (2 * functionParameterCount));
        }
        codeSegment.append(functionName).append(" ENDP\n\n");
    }

    void writeAssembly() {
        if (totalErrors() > 0) {
            writeIntoAssemblyFile("; no code generated: the program has errors\n");
            return;
        }
        writeIntoAssemblyFile(".MODEL SMALL\n.STACK 1000H\n.DATA\n\tnumber DB \"00000$\"\n");
        writeIntoAssemblyFile(dataSegment.toString());
        writeIntoAssemblyFile(".CODE\n");
        writeIntoAssemblyFile(codeSegment.toString());
        writeIntoAssemblyFile(PRINT_LIBRARY);
    }

    // the output procedures given with the assignment: print_output prints
    // AX as a signed decimal number, new_line moves to the next line
    static final String PRINT_LIBRARY =
          ";-------------------------------\n"
        + "; print library\n"
        + ";-------------------------------\n"
        + "new_line proc\n"
        + "push ax\n"
        + "push dx\n"
        + "mov ah,2\n"
        + "mov dl,0Dh\n"
        + "int 21h\n"
        + "mov ah,2\n"
        + "mov dl,0Ah\n"
        + "int 21h\n"
        + "pop dx\n"
        + "pop ax\n"
        + "ret\n"
        + "new_line endp\n"
        + "print_output proc  ;print what is in ax\n"
        + "push ax\n"
        + "push bx\n"
        + "push cx\n"
        + "push dx\n"
        + "push si\n"
        + "lea si,number\n"
        + "mov bx,10\n"
        + "add si,4\n"
        + "cmp ax,0\n"
        + "jnge negate\n"
        + "print:\n"
        + "xor dx,dx\n"
        + "div bx\n"
        + "mov [si],dl\n"
        + "add [si],'0'\n"
        + "dec si\n"
        + "cmp ax,0\n"
        + "jne print\n"
        + "inc si\n"
        + "lea dx,si\n"
        + "mov ah,9\n"
        + "int 21h\n"
        + "pop si\n"
        + "pop dx\n"
        + "pop cx\n"
        + "pop bx\n"
        + "pop ax\n"
        + "ret\n"
        + "negate:\n"
        + "push ax\n"
        + "mov ah,2\n"
        + "mov dl,'-'\n"
        + "int 21h\n"
        + "pop ax\n"
        + "neg ax\n"
        + "jmp print\n"
        + "print_output endp\n"
        + ";-------------------------------\n"
        + "END main\n";

    // =====================================================================
    //  End of input
    // =====================================================================

    // start : program -- completes the log (the last entry, the global scope
    // table and the totals) and writes the code file
    void endOfInput(Token lastToken) {
        int lastLine = (lastToken == null) ? currentLine() : lastToken.getLine();
        writeIntoParserLogFile("Line " + lastLine + ": start : program\n");
        writeIntoParserLogFile(symbolTable.generateAllScopeTableString());
        writeIntoParserLogFile("Total lines: " + lastLine);
        writeIntoParserLogFile("Total errors: " + totalErrors() + "\n");
        writeAssembly();
    }
}

start
@init {
    addErrorListener(syntaxErrorListener);
    setErrorHandler(syntaxErrorStrategy);
}
    : p=program EOF
    ;
    // in a finally block, so that the log and code.asm are completed even
    // when the input ends in a syntax error
    finally { endOfInput($p.stop); }

program returns [String text = ""]
    : p=program u=unit
      {
        $text = $p.text + $u.text;
        log("program : program unit", $text);
      }
    | u=unit
      {
        $text = $u.text;
        log("program : unit", $text);
      }
    ;

// a unit with a syntax error is discarded (see productionRecognised)
unit returns [String text = ""]
@after {
    if (!productionRecognised()) {
        $text = "";
    }
}
    : vd=var_declaration
      {
        $text = $vd.text + "\n";
        log("unit : var_declaration", $text);
      }
    | fdec=func_declaration
      {
        $text = $fdec.text;
        log("unit : func_declaration", $text);
      }
    | fdef=func_definition
      {
        $text = $fdef.text + "\n";
        log("unit : func_definition", $text);
      }
    ;

func_declaration returns [String text = ""]
    : t=type_specifier ID LPAREN pl=parameter_list RPAREN SEMICOLON
      {
        declareFunction($t.type, $ID.text, $pl.parameters);
        $text = $t.text + " " + $ID.text + "(" + $pl.text + ");\n";
        log("func_declaration : type_specifier ID LPAREN parameter_list RPAREN SEMICOLON", $text);
      }
    | t=type_specifier ID LPAREN RPAREN SEMICOLON
      {
        declareFunction($t.type, $ID.text, new ArrayList<>());
        $text = $t.text + " " + $ID.text + "();\n";
        log("func_declaration : type_specifier ID LPAREN RPAREN SEMICOLON", $text);
      }
    ;

func_definition returns [String text = ""]
    : t=type_specifier ID LPAREN pl=parameter_list RPAREN
      { beginFunctionDefinition($t.type, $ID.text, $pl.parameters); }
      cs=compound_statement
      {
        endFunctionDefinition();
        $text = $t.text + " " + $ID.text + "(" + $pl.text + ")" + $cs.text;
        log("func_definition : type_specifier ID LPAREN parameter_list RPAREN compound_statement", $text);
      }
    | t=type_specifier ID LPAREN RPAREN
      { beginFunctionDefinition($t.type, $ID.text, new ArrayList<>()); }
      cs=compound_statement
      {
        endFunctionDefinition();
        $text = $t.text + " " + $ID.text + "()" + $cs.text;
        log("func_definition : type_specifier ID LPAREN RPAREN compound_statement", $text);
      }
    ;

parameter_list returns [String text = "", List<Parameter> parameters = new ArrayList<>()]
    : pl=parameter_list COMMA t=type_specifier ID
      {
        $parameters = $pl.parameters;
        addParameter($parameters, $t.type, $ID.text);
        $text = $pl.text + "," + $t.text + " " + $ID.text;
        log("parameter_list : parameter_list COMMA type_specifier ID", $text);
      }
    | pl=parameter_list COMMA t=type_specifier
      {
        $parameters = $pl.parameters;
        $parameters.add(new Parameter($t.type, null));
        $text = $pl.text + "," + $t.text;
        log("parameter_list : parameter_list COMMA type_specifier", $text);
      }
    | t=type_specifier ID
      {
        $parameters.add(new Parameter($t.type, $ID.text));
        $text = $t.text + " " + $ID.text;
        log("parameter_list : type_specifier ID", $text);
      }
    | t=type_specifier
      {
        $parameters.add(new Parameter($t.type, null));
        $text = $t.text;
        log("parameter_list : type_specifier", $text);
      }
    | pl=parameter_list unexpected_tokens          // error production
      {
        $parameters = $pl.parameters;
        $text = $pl.text;
      }
    ;

// the scope lasts as long as the rule, also when a syntax error ends it early
compound_statement returns [String text = ""]
@init { openScope(); }
    : LCURL ss=statements RCURL
      {
        $text = "{\n" + $ss.text + "}\n";
        log("compound_statement : LCURL statements RCURL", $text);
        logScopeTables();
      }
    | LCURL RCURL
      {
        $text = "{}\n";
        log("compound_statement : LCURL RCURL", $text);
        logScopeTables();
      }
    ;
    finally { closeScope(); }

var_declaration returns [String text = ""]
    : t=type_specifier { declarationType = $t.type; } dl=declaration_list sm=SEMICOLON
      {
        logProduction("var_declaration : type_specifier declaration_list SEMICOLON");
        if ($t.type.equals(VOID_TYPE)) {
            semanticError("Variable type cannot be void");
        }
        $text = $t.text + " " + $dl.text + ";";
        logText($text);
      }
    | t=type_specifier de=declaration_list_err sm=SEMICOLON
      {
        reportSyntaxError($sm.getLine(), $de.error_name);
        $text = $t.text + ";";
      }
    ;

declaration_list_err
    returns [String error_name]
    : { $error_name = "syntax error"; }
    ;

// Bison recovers from a syntax error with the rules that contain its token
// `error`. ANTLR has no such token: the error productions of parameter_list
// and declaration_list match the unexpected tokens themselves, and then
// the rest of the list is parsed. The first one cannot continue the list
// or its last item (an ID can follow a type, a '[' an ID, and a '(' makes
// `type ID (` a function), so that valid input never takes an error
// production; the next ones are skipped up to a comma, a semicolon, a ')'
// or a brace.
unexpected_tokens
@init { syntaxErrorStrategy.reportUnexpectedToken(this); }
    : ~(COMMA | SEMICOLON | RPAREN | LCURL | RCURL | ID | LTHIRD | LPAREN)
      ~(COMMA | SEMICOLON | RPAREN | LCURL | RCURL)*
    ;

type_specifier
    returns [String type = ERROR_TYPE]
    : INT
      {
        $type = INT_TYPE;
        log("type_specifier : INT", $INT.text);
      }
    | FLOAT
      {
        $type = FLOAT_TYPE;
        log("type_specifier : FLOAT", $FLOAT.text);
      }
    | VOID
      {
        $type = VOID_TYPE;
        log("type_specifier : VOID", $VOID.text);
      }
    ;

declaration_list returns [String text = ""]
    : dl=declaration_list COMMA ID
      {
        declareVariable($ID.text, 0);
        $text = $dl.text + "," + $ID.text;
        log("declaration_list : declaration_list COMMA ID", $text);
      }
    | dl=declaration_list COMMA ID LTHIRD CONST_INT RTHIRD
      {
        declareVariable($ID.text, Integer.parseInt($CONST_INT.text));
        $text = $dl.text + "," + $ID.text + "[" + $CONST_INT.text + "]";
        log("declaration_list : declaration_list COMMA ID LTHIRD CONST_INT RTHIRD", $text);
      }
    | ID
      {
        declareVariable($ID.text, 0);
        $text = $ID.text;
        log("declaration_list : ID", $text);
      }
    | ID LTHIRD CONST_INT RTHIRD
      {
        declareVariable($ID.text, Integer.parseInt($CONST_INT.text));
        $text = $ID.text + "[" + $CONST_INT.text + "]";
        log("declaration_list : ID LTHIRD CONST_INT RTHIRD", $text);
      }
    | dl=declaration_list unexpected_tokens       // error production
      {
        $text = $dl.text;
      }
    ;

statements returns [String text = ""]
    : s=statement
      {
        $text = $s.text;
        log("statements : statement", $text);
      }
    | ss=statements s=statement
      {
        $text = $ss.text + $s.text;
        log("statements : statements statement", $text);
      }
    ;

// a statement with a syntax error is discarded (see productionRecognised)
statement returns [String text = ""]
@init { emitComment("line " + getCurrentToken().getLine()); }
@after {
    if (!productionRecognised()) {
        $text = "";
    }
}
    : vd=var_declaration
      {
        $text = $vd.text + "\n";
        log("statement : var_declaration", $text);
      }
    | es=expression_statement
      {
        $text = $es.text + "\n";
        log("statement : expression_statement", $text);
      }
    | cs=compound_statement
      {
        $text = $cs.text;
        log("statement : compound_statement", $text);
      }
    | FOR LPAREN es1=expression_statement
      {
        String test = newLabel(), step = newLabel(), body = newLabel(), exit = newLabel();
        emitLabel(test);
      }
      es2=expression_statement
      {
        if (!$es2.empty) {
            emitJumpIfZero(exit);           // the condition is in AX
        }
        emit("JMP " + body);
        emitLabel(step);
      }
      e=expression RPAREN
      {
        emit("POP AX");                     // the value of the step is not used
        emit("JMP " + test);
        emitLabel(body);
      }
      s=statement
      {
        emit("JMP " + step);
        emitLabel(exit);
        $text = "for(" + $es1.text + $es2.text + $e.text + ")" + $s.text;
        log("statement : FOR LPAREN expression_statement expression_statement expression RPAREN statement", $text);
      }
    // The two productions of the if statement are left-factored. As two
    // alternatives, ANTLR would have to read the whole first statement to
    // choose one, and a syntax error in it would make the whole if
    // statement fail. An ELSE belongs to the nearest if, as in C: ANTLR
    // takes the first branch when both are possible.
    | IF LPAREN e=expression RPAREN
      {
        String otherwise = newLabel();
        emitJumpIfFalse(otherwise);
      }
      s1=statement
      ( ELSE
        {
            String end = newLabel();
            emit("JMP " + end);
            emitLabel(otherwise);
        }
        s2=statement
        {
            emitLabel(end);
            $text = "if (" + $e.text + ")" + $s1.text + "else\n" + $s2.text;
            log("statement : IF LPAREN expression RPAREN statement ELSE statement", $text);
        }
      | /* no ELSE */
        {
            emitLabel(otherwise);
            readAheadToken = getCurrentToken();     // see currentLine
            $text = "if (" + $e.text + ")" + $s1.text;
            log("statement : IF LPAREN expression RPAREN statement", $text);
        }
      )
    | WHILE
      {
        String test = newLabel(), exit = newLabel();
        emitLabel(test);
      }
      LPAREN e=expression RPAREN
      { emitJumpIfFalse(exit); }
      s=statement
      {
        emit("JMP " + test);
        emitLabel(exit);
        $text = "while (" + $e.text + ")" + $s.text;
        log("statement : WHILE LPAREN expression RPAREN statement", $text);
      }
    | print=(PRINTLN | PRINTF) LPAREN ID RPAREN SEMICOLON
      {
        // println and printf are the same statement (the samples use printf)
        logProduction("statement : PRINTLN LPAREN ID RPAREN SEMICOLON");
        SymbolInfo variable = useVariable($ID.text);
        $text = $print.text + "(" + $ID.text + ");\n";
        logText($text);
        emitPrint(variable);
      }
    | RETURN e=expression SEMICOLON
      {
        $text = "return " + $e.text + ";\n";
        log("statement : RETURN expression SEMICOLON", $text);
        emitReturn();
      }
    ;

// an expression statement leaves the stack as it was, and the value of its
// expression in AX (the condition of a for loop is tested there)
expression_statement returns [String text = "", boolean empty]
    : SEMICOLON
      {
        $empty = true;
        $text = ";";
        log("expression_statement : SEMICOLON", $text);
      }
    | e=expression SEMICOLON
      {
        emit("POP AX");
        $text = $e.text + ";";
        log("expression_statement : expression SEMICOLON", $text);
      }
    ;

// The code of `variable` only pushes the index of an array element; the
// rule using the variable loads or stores it.
variable returns [String text = "", String type = ERROR_TYPE, SymbolInfo symbol, boolean element]
    : ID
      {
        logProduction("variable : ID");
        $symbol = useVariable($ID.text);
        $type = typeOf($symbol);
        $text = $ID.text;
        logText($text);
      }
    | ID LTHIRD e=expression RTHIRD
      {
        logProduction("variable : ID LTHIRD expression RTHIRD");
        $symbol = useArrayElement($ID.text, $e.type);
        $type = typeOf($symbol);
        $element = true;
        $text = $ID.text + "[" + $e.text + "]";
        logText($text);
      }
    ;

// "logic expression" and "unary expression" (below) are spelled as in the
// reference logs
expression returns [String text = "", String type = ERROR_TYPE]
    : le=logic_expression
      {
        $type = $le.type;
        $text = $le.text;
        log("expression : logic expression", $text);
      }
    | v=variable ASSIGNOP le=logic_expression
      {
        logProduction("expression : variable ASSIGNOP logic_expression");
        $type = assignmentType($v.type, $le.type);
        $text = $v.text + "=" + $le.text;
        logText($text);
        emitStore($v.symbol, $v.element);
      }
    ;

logic_expression returns [String text = "", String type = ERROR_TYPE]
    : re=rel_expression
      {
        $type = $re.type;
        $text = $re.text;
        log("logic_expression : rel_expression", $text);
      }
    | r1=rel_expression op=LOGICOP
      {
        String decided = newLabel();
        emitShortCircuit($op.text, decided);
      }
      r2=rel_expression
      {
        emitShortCircuit($op.text, decided);
        emitLogicalResult($op.text, decided);
        logProduction("logic_expression : rel_expression LOGICOP rel_expression");
        $type = checkOperands($r1.type, $r2.type) ? INT_TYPE : ERROR_TYPE;
        $text = $r1.text + $op.text + $r2.text;
        logText($text);
      }
    ;

rel_expression returns [String text = "", String type = ERROR_TYPE]
    : se=simple_expression
      {
        $type = $se.type;
        $text = $se.text;
        log("rel_expression : simple_expression", $text);
      }
    | s1=simple_expression op=RELOP s2=simple_expression
      {
        logProduction("rel_expression : simple_expression RELOP simple_expression");
        $type = checkOperands($s1.type, $s2.type) ? INT_TYPE : ERROR_TYPE;
        $text = $s1.text + $op.text + $s2.text;
        logText($text);
        emitComparison($op.text);
      }
    ;

simple_expression returns [String text = "", String type = ERROR_TYPE]
    : t=term
      {
        $type = $t.type;
        $text = $t.text;
        log("simple_expression : term", $text);
      }
    | se=simple_expression op=ADDOP t=term
      {
        logProduction("simple_expression : simple_expression ADDOP term");
        $type = checkOperands($se.type, $t.type) ? arithmeticType($se.type, $t.type) : ERROR_TYPE;
        $text = $se.text + $op.text + $t.text;
        logText($text);
        emitArithmetic($op.text);
      }
    ;

term returns [String text = "", String type = ERROR_TYPE]
    : u=unary_expression
      {
        $type = $u.type;
        $text = $u.text;
        log("term : unary_expression", $text);
      }
    | t=term op=MULOP u=unary_expression
      {
        logProduction("term : term MULOP unary_expression");
        $type = multiplicationType($op.text, $t.type, $u.type, $u.value);
        $text = $t.text + $op.text + $u.text;
        logText($text);
        emitArithmetic($op.text);
      }
    ;

// value: the value of an integer constant operand (null for other operands)
unary_expression returns [String text = "", String type = ERROR_TYPE, Integer value]
    : op=ADDOP u=unary_expression
      {
        logProduction("unary_expression : ADDOP unary_expression");
        $type = checkOperands($u.type) ? $u.type : ERROR_TYPE;
        $text = $op.text + $u.text;
        logText($text);
        if ($op.text.equals("-")) {
            emitNegation();
        }
      }
    | NOT u=unary_expression
      {
        logProduction("unary_expression : NOT unary expression");
        $type = checkOperands($u.type) ? INT_TYPE : ERROR_TYPE;
        $text = "!" + $u.text;
        logText($text);
        emitNot();
      }
    | f=factor
      {
        $type = $f.type;
        $value = $f.value;
        $text = $f.text;
        log("unary_expression : factor", $text);
      }
    ;

factor returns [String text = "", String type = ERROR_TYPE, Integer value]
    : v=variable
      {
        $type = $v.type;
        $text = $v.text;
        log("factor : variable", $text);
        emitLoad($v.symbol, $v.element);
      }
    | ID LPAREN al=argument_list RPAREN
      {
        logProduction("factor : ID LPAREN argument_list RPAREN");
        $type = callType($ID.text, $al.types);
        $text = $ID.text + "(" + $al.text + ")";
        logText($text);
        emitCall($ID.text);
      }
    | LPAREN e=expression RPAREN
      {
        $type = $e.type;
        $text = "(" + $e.text + ")";
        log("factor : LPAREN expression RPAREN", $text);
      }
    | CONST_INT
      {
        $type = INT_TYPE;
        $value = Integer.valueOf($CONST_INT.text);
        $text = $CONST_INT.text;
        log("factor : CONST_INT", $text);
        emitConstant($CONST_INT.text);
      }
    | CONST_FLOAT
      {
        $type = FLOAT_TYPE;
        $text = formatFloat($CONST_FLOAT.text);
        log("factor : CONST_FLOAT", $text);
        // the generated code computes with 16-bit integers only
        emitConstant(String.valueOf((int) Double.parseDouble($CONST_FLOAT.text)));
      }
    | v=variable INCOP
      {
        $type = $v.type;
        $text = $v.text + "++";
        log("factor : variable INCOP", $text);
        emitPostfix($v.symbol, $v.element, "INC");
      }
    | v=variable DECOP
      {
        $type = $v.type;
        $text = $v.text + "--";
        log("factor : variable DECOP", $text);
        emitPostfix($v.symbol, $v.element, "DEC");
      }
    ;

argument_list returns [String text = "", List<String> types = new ArrayList<>()]
    : a=arguments
      {
        $types = $a.types;
        $text = $a.text;
        log("argument_list : arguments", $text);
      }
    | /* empty */
      {
        log("argument_list : ", $text);
      }
    ;

// the code of each argument pushes its value (from left to right)
arguments returns [String text = "", List<String> types = new ArrayList<>()]
    : a=arguments COMMA le=logic_expression
      {
        $types = $a.types;
        $types.add($le.type);
        $text = $a.text + "," + $le.text;
        log("arguments : arguments COMMA logic_expression", $text);
      }
    | le=logic_expression
      {
        $types.add($le.type);
        $text = $le.text;
        log("arguments : logic_expression", $text);
      }
    ;
