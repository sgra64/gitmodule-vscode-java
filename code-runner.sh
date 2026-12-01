# Code-Runner launch shell-script that collects and compiles *.java files and,
# if successfull, runs main() in 'Application' or 'application.Application'.
# 
[ -f Appliction.java ] && {
        TOP="."; MAIN="Application"
    } || {
        TOP="src/main"; TARGET="-d target/classes"; MAIN="application.Application"
    }

# collect .java source files to compile
SRC=($(find "$TOP" -name '*.java' -not -name "*temp*.java"))

# compile and run SRC
# - javac $TARGET src/main/*.java src/main/**/*.java
# 
echo -n "compiling ${#SRC[@]} source files... " &&
    javac ${SRC[@]} $TARGET &&
    echo -e "done.\nrunning: $MAIN" &&
    java $MAIN
