//===------------------------------------------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Pass that strips array.* operand bundles attached to LoadInst and StoreInst
// once loop-nest analyses and transformations have finished.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_TRANSFORMS_SCALAR_DROPARRAYBUNDLEOPERANDS_H
#define LLVM_TRANSFORMS_SCALAR_DROPARRAYBUNDLEOPERANDS_H

#include "llvm/IR/PassManager.h"
#include "llvm/Support/Compiler.h"

namespace llvm {

struct DropArrayBundleOperandsPass
    : public OptionalPassInfoMixin<DropArrayBundleOperandsPass> {
  LLVM_ABI PreservedAnalyses run(Function &F, FunctionAnalysisManager &AM);
};

} // end namespace llvm

#endif // LLVM_TRANSFORMS_SCALAR_DROPARRAYBUNDLEOPERANDS_H
