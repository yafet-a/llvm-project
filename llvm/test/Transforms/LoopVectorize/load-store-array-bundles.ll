; RUN: opt -passes='loop-vectorize' -force-vector-width=4 -force-vector-interleave=1 -verify-each -S %s | FileCheck %s
; RUN: opt -passes='default<O3>' -enable-loopinterchange=false -verify-each -disable-output %s

target triple = "aarch64-unknown-linux-gnu"

define void @copy(ptr noalias %a, ptr noalias %b, i64 %n) {
; CHECK-LABEL: define void @copy(
; CHECK: vector.body:
; CHECK-NOT: array.extents
; CHECK: load <4 x i32>, ptr {{.*}}, align 4{{$}}
; CHECK: store <4 x i32> {{.*}}, ptr {{.*}}, align 4{{$}}
entry:
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %next, %loop ]
  %ap = getelementptr i32, ptr %a, i64 %i
  %bp = getelementptr i32, ptr %b, i64 %i
  %v = load i32, ptr %ap [ "array.extents"(ptr %a, i64 %n), "array.subscripts"(i64 %i) ]
  store i32 %v, ptr %bp [ "array.extents"(ptr %b, i64 %n), "array.subscripts"(i64 %i) ]
  %next = add nuw i64 %i, 1
  %done = icmp eq i64 %next, %n
  br i1 %done, label %exit, label %loop
exit:
  ret void
}
