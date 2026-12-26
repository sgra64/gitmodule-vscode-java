# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# VSCode Code-Runner launch script
# usage:
#  - code-runner.sh [--run] <args>
# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# 
[ ! -d src ] && echo "must run in project directory" && return 1

[ -f pom.xml ] && {
    maven_project=true
    src_path="./src/main/java"
    res_path="./src/main/resources"
} || {
    maven_project=false
    src_path="./src/main"
    res_path="./src/resources"
}

# create file 'target/.main-class'
function build_mainclass_file() {
    local mcfile="target/.main-class"
    [ ! -f $mcfile ] &&
        echo "scanning for classes with main() function..." &&
        mkdir -p target &&
        mainclass > $mcfile &&
        echo "- created '$mcfile' with '$(cat $mcfile)'"
}

# create file 'target/.classpath'
function build_classfile_file() {
    local cpfile="target/.classpath"
    [ ! -f $cpfile ] && {
        mkdir -p target &&
        echo -n "- creating '$cpfile'... " &&
        classpath > $cpfile && echo "done."
    }
    return 0
}

# create files 'target/.modulepath' and 'target/.module'
function build_module_files() {
    local mpfile="target/.modulepath"
    local mdfile="target/.module"
    [ ! -f $mpfile ] && {
        local mod=$(module)
        [ "$mod" ] &&
            mkdir -p target &&
            echo -n "- creating '$mpfile'... " &&
            modulepath > $mpfile && echo "done." &&
            echo -n "- creating '$mdfile'... " &&
            echo $mod > $mdfile && echo "done."
    }
}

# find file 'module-info' and extract the module-name
function module() {
    # find 'module-info.java'; if present, strip java comments (-E) and
    # extract the module name that follows keyword 'module'.
    local module_info=$(find src -type f -name 'module-info.java' -print -quit)
    [ "$module_info" ] &&
        sed -E '
            :loop
            s~/\*([^*]|\*+[^*/])*\*+/~ ~g
            /\/\*/!b end
            $!{ N; b loop; }
            :end
            s~//.*~~' $module_info \
        | sed -nE 's/.*[[:space:]]*module[[:space:]]+([^[:space:]]+)[[:space:]]*\{.*/\1/p' \
        | head -n 1
}

# scan java files for a main()-function, output as package path, e.g. 'application.Application'
function mainclass() {
    grep -rl --include='*.java' \
        -E 'public\s+(static\s+final\s+|final\s+static\s+|static\s+)?void\s+main\s*\(' . \
        | sed -E 's|^(\./)?'${src_path^./}/'||; s|\.java$||; s|/|.|g'
}

# output classpath created by maven of from local libs folders
function classpath() {
    if [ "$maven_project" = true ]; then
        # mvn -q dependency:build-classpath -Dmdep.outputFile=$cpfile
        # filter classpath line by at least having 10 '/' or '\' and ends with '.jar' followed by '\n'
        echo -n "target/classes"$(seperator)$(mvn dependency:build-classpath | \
            sed -En -e 's/\\/\//g' -e 's/\r//g' -e '/(^[/\\]*){10}.*jar$/p')
    else
        readarray -t dirs < <(libs_paths)
        local jars=(target/classes target/resources) &&
        for dir in ${dirs[@]}; do
            for j in $dir/*.jar; do
                if [[ ! $j =~ (apiguardian-api|junit-platform-commons|opentest4j) ]]; then
                    jars+=($j)
                fi
            done
        done && local cp=${jars[@]} && echo "${cp// /$(seperator)}"
    fi
}

# set CLASSPATH and MODULEPATH, MODULE for modular projects
function set_classpath() {
    # fetch CLASSPATH from cache file '.classpath', build if not present
    [ ! -f target/.classpath ] &&
        unset CLASSPATH MODULEPATH MODULE &&
        build_classfile_file && build_module_files
    # 
    export CLASSPATH="$( < target/.classpath)"
    # 
    [ -f target/.modulepath ] &&
        export MODULEPATH="$( < target/.modulepath)" &&
        export MODULE="$( < target/.module)"
}

# convert libs folders to modulepath
function modulepath() {
    readarray -t modules < <(libs_paths)
    local mp="target/classes "${modules[@]} && echo "${mp// /$(seperator)}"
}

# return classpath separator, ';' on Windows and ':' otherwise
function seperator() {
    [[ $PATH =~ (Program Files) ]] && echo ";" || echo ":"
}

# return paths to libs packages, if present
function libs_paths() {
    find libs/** -type d \( -path 'libs/jacoco' -o -path 'libs/exclude_more' \) -prune -o -type d -print
}

# compile source code incrementally, use '-a' or '--all' to compile all sources
function compile() {
    set_classpath
    [ "$1" = "-a" -o "$1" = "--all" ] && {
        # full compile
        local src=($(find ${src_path} -name '*.java' -not -name '*temp*.java'))
    } || {
        # incremental compile of only files with newer source timestamps than compiled files
        local src=($(find "${src_path#./}" -name '*.java' -not -name 'package-info.java' -not -name '*temp*.java' -exec sh -c '
            for src; do
                rel=${src#'${src_path#./}'}
                cls="target/classes/${rel%.java}.class"
                if [ ! -e "$cls" ] || [ "$src" -nt "$cls" ]; then
                    printf "%s\n" "$src"
                fi
            done
            ' _ {} +
        ));
    }
    [[ ${#src[@]} -eq 0 ]] && true || {     # 'true' sets exit value to 0
        echo "compiling ${#src[@]} source files... " &&
        javac -encoding UTF-8 "${src[@]}" -d target/classes &&
        cp -R $res_path/. target/classes 2>/dev/null
    }
    return $?
}

# compile and run code
function run() {
    [ -z "$1" -a -f .args ] &&
        local args="$( < .args) $@" || local args="$@"
    # 
    # compile only if no '*.class' files are present, else only set CLASSPATH
    [ -z "$(find target/classes -name '*.class')" ] && compile || set_classpath
    # 
    # fetch MAINCLASS from cache file, build if not present
    [ -z "$MAINCLASS" ] && {
        [ ! -f target/.main-class ] && build_mainclass_file
        export MAINCLASS="$( < target/.main-class)"
    }
    # 
    # set local variable 'main'
    [ "$MODULEPATH" ] && {
        local main="-p $MODULEPATH -m $MODULE/$MAINCLASS"
    } || {
        local main="$MAINCLASS"
    }
    java -cp "$CLASSPATH" -Dfile.encoding=UTF-8 -Dsun.stdout.encoding=UTF-8 $main $args
    return $?   # return exit code of 'java' command
}

# remove all definitions created by this script
function wipe() {
    unset -f build_mainclass_file build_classfile_file build_module_files \
        module mainclass classpath set_classpath modulepath seperator \
        libs_paths compile run wipe
    unset CLASSPATH MODULEPATH MODULE MAINCLASS
    rm -f target/.classpath target/.main-class target/.modulepath target/.module
}


# execute with '--run' in Code Runner 'java'-launch target
[ "$1" = "--run" ] && shift && run || true
