# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# VSCode Code-Runner launch script
# usage:
#  - code-runner.sh [--run]
# - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
# 
[ -f pom.xml ] && maven_project=true && src_path="./src/main" || {
    maven_project=false
    src_path="./src"
}

# create file 'target/.main-class'
function build_mainclass() {
    local mcfile="target/.main-class"
    [ ! -f $mcfile ] &&
        echo "scanning for classes with main() function..." &&
        mkdir -p target &&
        mainclass > $mcfile &&
        echo "- created '$mcfile' with '$(cat $mcfile)'"
}

function build_classpath() {
    local cpfile="target/.classpath"
    [ ! -f $cpfile ] &&
        echo "creating '$cpfile'" &&
        mkdir -p target &&
        echo -e "$(classpath)" > $cpfile
}
# create file 'target/.classpath'
# function build_classpath() {
#     local cpfile="target/.classpath"
#     local mod=$(module)
#     [ "$mod" ] && local main="\n -p \"$(modulepath)\"\n -m $mod/$(mainclass)" || local main="$(mainclass)"
#     [ ! -f $cpfile ] &&
#         echo "creating $cpfile" &&
#         local cp=$(classpath) &&
#         mkdir -p target &&
#         echo -e "-cp \"$cp\" $main" > $cpfile
# }

# find module-info file and extract the module-name or return nothing
function module() {
    [ "$maven_project" = true ] || echo "se1_play"
}

# scan *.java files for a main()-function, output as 'application.Application'
function mainclass() {
    # path="./src/main/java/"  # must match that pattern
    grep -rl --include='*.java' \
        -E 'public\s+(static\s+final\s+|final\s+static\s+|static\s+)?void\s+main\s*\(' . \
        | sed -e 's|^\'${src_path}/java/'||; s|\.java$||; s|/|.|g'
}

# scan libs folders for .jar files
function classpath() {
    if [ "$maven_project" = true ]; then
        # mvn -q dependency:build-classpath -Dmdep.outputFile=$cpfile
        echo -n "target/classes"$(seperator)$(mvn dependency:build-classpath | \
            grep -iE '^\[(INFO|WARNING)\]' -v | sed -e 's|\\|/|g')
    else
        readarray -t dirs < <(libs_paths)
        local jars=(target/classes target/resources) &&
        for dir in $(dirs); do
            for j in $dir/*.jar; do
                if [[ ! $j =~ (apiguardian-api|junit-platform-commons|opentest4j) ]]; then
                    jars+=($j)
                fi
            done
        done && local cp=${jars[@]} && echo "${cp// /$(seperator)}"
    fi
}

# convert libs folders to modulepath
function modulepath() {
    readarray -t dirs < <(dirs)
    local mp="target/classes "${dirs[@]} && echo "${mp// /$(seperator)}"
}

# return ";" on Windows and ":" otherwise
function seperator() {
    [[ $PATH =~ (Program Files) ]] && echo ";" || echo ":"
}

# return paths to library packages
function libs_paths() {
    find libs/** -type d \( -path 'libs/jacoco' -o -path 'libs/exclude_more' \) -prune -o -type d -print
}


function compile() {
    [ ! -f target/.classpath ] && unset CLASSPATH && build_classpath
    [ -z "$CLASSPATH" ] && export CLASSPATH="$( < target/.classpath)"
    # 
    SRC=($(find ${src_path/java/} -name '*.java' -not -name '*temp*.java'))
    echo "compiling ${#SRC[@]} source files... "
    javac -encoding UTF-8 $(find ${path} -name '*.java') -d target/classes
    cp $src_path/resources/application.* target/classes 2>/dev/null
}

function run() {
    # compile only if 'target/classes' is not present or is empty with "java.autobuild.enabled": true
    if ! ls target/classes/* >/dev/null 2>/dev/null; then
        compile
    fi
    # fetch MAIN_CLASS from cache file, build if not present
    [ ! -f target/.classpath ] && unset CLASSPATH && build_classpath
    export CLASSPATH="$( < target/.classpath)"
    # 
    # fetch MAIN_CLASS from cache file, build if not present
    [ ! -f target/.main-class ] && build_mainclass
    local MAIN_CLASS="$( < target/.main-class)"
    # 
    # echo "running: $MAIN_CLASS"
    java -cp "$CLASSPATH" -Dfile.encoding=UTF-8 -Dsun.stdout.encoding=UTF-8 $MAIN_CLASS $@
}

function wipe() {
    unset -f build_mainclass build_classpath module mainclass \
                classpath modulepath seperator libs_paths compile run wipe
    unset CLASSPATH
    rm -f target/.classpath target/.main-class
}

# execute run() with '--run' only to source functions without execution
if test "$1" = "--run"; then
    run
fi
