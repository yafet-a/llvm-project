; RUN: opt -passes="print<da>" -disable-output < %s 2>&1 | FileCheck %s
; RUN: opt -S < %s | FileCheck %s --check-prefix=ROUNDTRIP
; RUN: llvm-as < %s | llvm-dis | FileCheck %s --check-prefix=ROUNDTRIP
; RUN: opt -passes="drop-array-bundles" -S < %s | FileCheck %s --check-prefix=DROPPED

; Verify that operand bundles ("array.extents", "array.subscripts") attached
; directly to LoadInst and StoreInst round-trip through textual IR and bitcode,
; are consumed directly by Delinearization and DependenceAnalysis without any
; llvm.assume instruction, and are cleanly stripped by drop-array-bundles.

; CHECK-LABEL: 'test_ls_bundle'
; CHECK:       da analyze - anti [0 0|<]!

; ROUNDTRIP-LABEL: define void @test_ls_bundle(
; ROUNDTRIP:       load double, ptr %gep, align 8 [ "array.extents"(ptr %a, i64 150, i64 150), "array.subscripts"(i64 %i, i64 %j) ]
; ROUNDTRIP:       store double %add, ptr %gep, align 8 [ "array.extents"(ptr %a, i64 150, i64 150), "array.subscripts"(i64 %i, i64 %j) ]

; DROPPED-LABEL: define void @test_ls_bundle(
; DROPPED-NOT:   array.extents
; DROPPED:       load double, ptr %gep, align 8{{$}}
; DROPPED:       store double %add, ptr %gep, align 8{{$}}

define void @test_ls_bundle(ptr noalias %a, i64 %n, i64 %m) {
entry:
  br label %outer

outer:
  %i = phi i64 [ 0, %entry ], [ %i.next, %outer.latch ]
  br label %inner

inner:
  %j = phi i64 [ 0, %outer ], [ %j.next, %inner ]
  %mul = mul nsw i64 %j, 150
  %idx = add nsw i64 %i, %mul
  %gep = getelementptr inbounds double, ptr %a, i64 %idx
  %v = load double, ptr %gep, align 8 [ "array.extents"(ptr %a, i64 150, i64 150), "array.subscripts"(i64 %i, i64 %j) ]
  %add = fadd double %v, 1.0
  store double %add, ptr %gep, align 8 [ "array.extents"(ptr %a, i64 150, i64 150), "array.subscripts"(i64 %i, i64 %j) ]
  %j.next = add nuw nsw i64 %j, 1
  %jc = icmp eq i64 %j.next, %m
  br i1 %jc, label %outer.latch, label %inner

outer.latch:
  %i.next = add nuw nsw i64 %i, 1
  %ic = icmp eq i64 %i.next, %n
  br i1 %ic, label %exit, label %outer

exit:
  ret void
}

; Loop-variant extents must not be trusted across iterations.
; CHECK-LABEL: 'test_loop_variant_extent'
; CHECK:       da analyze - output [*]!
define void @test_loop_variant_extent(ptr noalias %base, ptr noalias %nptr, i64 %N) {
entry:
  br label %loop

loop:
  %i = phi i64 [ 0, %entry ], [ %inc, %loop ]
  %n = load i64, ptr %nptr, align 8
  %off = mul i64 %i, %n
  %p = getelementptr i8, ptr %base, i64 %off
  store i8 1, ptr %p, align 1 [ "array.extents"(ptr %base, i64 %n, i64 4), "array.subscripts"(i64 0, i64 %i) ]
  %inc = add nuw nsw i64 %i, 1
  %cmp = icmp ult i64 %inc, %N
  br i1 %cmp, label %loop, label %exit

exit:
  ret void
}
