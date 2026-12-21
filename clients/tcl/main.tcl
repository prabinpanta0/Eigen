# CLI: tclsh main.tcl <op> <a> [b]  |  tclsh main.tcl scale <scalar> <a>
# ops: add sub mul scale transpose det inverse
# Matrices use the literal format "1,2;3,4" (rows ';', entries ',').

set scriptDir [file dirname [info script]]
source [file join $scriptDir eigen.tcl]

proc usage {} {
    puts stderr "usage: eigen <op> <a> [b]"
    puts stderr "       eigen scale <scalar> <a>"
    puts stderr "ops: add sub mul scale transpose det inverse"
    exit 2
}

set op [lindex $argv 0]
set arity3 {add sub mul scale}
set arity2 {transpose det inverse}
if {$op in $arity3} {
    if {[llength $argv] != 3} { usage }
} elseif {$op in $arity2} {
    if {[llength $argv] != 2} { usage }
} else {
    usage
}

if {[catch {
    if {$op eq "scale"} {
        set result [eigen::format [eigen::scale \
            [eigen::parseLiteral [lindex $argv 2]] \
            [eigen::parseScalar [lindex $argv 1]]]]
    } elseif {$op eq "det"} {
        set result [eigen::formatNumber [eigen::det [eigen::parseLiteral [lindex $argv 1]]]]
    } elseif {$op eq "transpose"} {
        set result [eigen::format [eigen::transpose [eigen::parseLiteral [lindex $argv 1]]]]
    } elseif {$op eq "inverse"} {
        set result [eigen::format [eigen::inverse [eigen::parseLiteral [lindex $argv 1]]]]
    } else {
        set a [eigen::parseLiteral [lindex $argv 1]]
        set b [eigen::parseLiteral [lindex $argv 2]]
        set result [eigen::format [eigen::$op $a $b]]
    }
} msg]} {
    puts stderr "error: $msg"
    exit 1
}
puts $result
