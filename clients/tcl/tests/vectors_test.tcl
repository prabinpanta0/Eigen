# Runs the shared Eigen test vectors with plain Tcl.
# Usage: tclsh tests/vectors_test.tcl [path-to-vectors.txt]
# Default path is relative to the clients/tcl cwd.

set scriptDir [file dirname [info script]]
source [file join $scriptDir .. eigen.tcl]

set path [lindex $argv 0]
if {$path eq ""} { set path "../../tests/vectors.txt" }
if {[catch {set fh [open $path r]}]} {
    puts stderr "error: cannot open vectors file '$path'"
    exit 1
}
set content [read $fh]
close $fh

set tokens {}
foreach line [split $content "\n"] {
    set line [string trimright $line "\r"]
    set t [string trimleft $line]
    if {$t ne "" && [string index $t 0] eq "#"} { continue }
    foreach tok [regexp -all -inline {\S+} $line] { lappend tokens $tok }
}

set pos 0
proc peek {} {
    global pos tokens
    if {$pos >= [llength $tokens]} { return "" }
    return [lindex $tokens $pos]
}
proc nextTok {} {
    global pos tokens
    set t [peek]
    incr pos
    return $t
}
proc readMatrix {} {
    set r [nextTok]; set c [nextTok]
    if {![string is integer -strict $r] || ![string is integer -strict $c]} {
        error "malformed matrix dimensions in vectors file"
    }
    set m {}
    for {set i 0} {$i < $r} {incr i} {
        set row {}
        for {set j 0} {$j < $c} {incr j} {
            set v [nextTok]
            if {![string is double -strict $v] && ![string is integer -strict $v]} {
                error "malformed matrix entry in vectors file"
            }
            lappend row [expr {double($v)}]
        }
        lappend m $row
    }
    return $m
}
proc matricesClose {got expected tol} {
    if {[llength $got] != [llength $expected]} { return 0 }
    foreach grow $got erow $expected {
        if {[llength $grow] != [llength $erow]} { return 0 }
        foreach gv $grow ev $erow {
            if {![eigen::finite? $gv]} { return 0 }
            if {abs(double($gv) - double($ev)) > $tol} { return 0 }
        }
    }
    return 1
}

set passed 0; set failed 0
while {[peek] ne ""} {
    set kw [nextTok]
    if {$kw ne "case"} {
        puts stderr "error: expected 'case', got '$kw'"
        exit 1
    }
    set name [nextTok]; set op [nextTok]; set status [nextTok]
    set tol 1e-9; set scalar ""
    while {[peek] ne "" && [regexp {^[A-Za-z0-9_]+=.*$} [peek]]} {
        set kv [nextTok]
        lassign [split $kv "="] k v
        if {$k eq "tol"} { set tol [expr {double($v)}]
        } elseif {$k eq "scalar"} { set scalar [expr {double($v)}] }
    }
    if {[nextTok] ne "a"} { error "expected 'a' in case $name" }
    set a [readMatrix]
    set b ""
    if {[peek] eq "b"} { nextTok; set b [readMatrix] }
    set expected ""
    if {[peek] eq "expect"} { nextTok; set expected [readMatrix] }
    if {[peek] eq "end"} { nextTok }

    set okCall 1; set result ""
    if {[catch {
        switch -- $op {
            add { set result [eigen::add $a $b] }
            sub { set result [eigen::sub $a $b] }
            mul { set result [eigen::mul $a $b] }
            scale { set result [eigen::scale $a $scalar] }
            transpose { set result [eigen::transpose $a] }
            det { set result [list [list [eigen::det $a]]] }
            inverse { set result [eigen::inverse $a] }
            default { error "unknown op '$op'" }
        }
    }]} { set okCall 0 }

    if {$status eq "error"} {
        set caseOk [expr {!$okCall}]
    } elseif {$status eq "ok"} {
        set caseOk [expr {$okCall && [matricesClose $result $expected $tol]}]
    } else {
        set caseOk 0
    }
    if {$caseOk} {
        puts "ok $name"; incr passed
    } else {
        puts "FAIL $name"; incr failed
    }
}
puts "$passed passed, $failed failed, [expr {$passed + $failed}] total"
exit [expr {$failed > 0 ? 1 : 0}]
