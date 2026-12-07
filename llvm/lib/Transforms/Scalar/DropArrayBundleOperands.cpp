//===------------------------------------------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Transforms/Scalar/DropArrayBundleOperands.h"
#include "llvm/IR/InstIterator.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/ValueHandle.h"
#include "llvm/Transforms/Utils/Local.h"

using namespace llvm;

PreservedAnalyses
DropArrayBundleOperandsPass::run(Function &F, FunctionAnalysisManager &AM) {
  SmallVector<Instruction *, 16> BundledMemInsts;
  for (Instruction &I : instructions(F)) {
    // In-place dropping leaves inactive operands in the allocation.
    if (auto *LI = dyn_cast<LoadInst>(&I); LI && LI->getNumOperands() != 1)
      BundledMemInsts.push_back(LI);
    else if (auto *SI = dyn_cast<StoreInst>(&I); SI && SI->getNumOperands() != 2)
      BundledMemInsts.push_back(SI);
  }
  if (BundledMemInsts.empty())
    return PreservedAnalyses::all();

  SmallVector<WeakTrackingVH, 32> DeadBundleArgs;
  for (Instruction *I : BundledMemInsts) {
    if (auto *LI = dyn_cast<LoadInst>(I)) {
      for (unsigned k = 1, e = LI->getNumOperands(); k != e; ++k)
        DeadBundleArgs.push_back(LI->getOperand(k));
      LoadInst *NewLI = LI->cloneWithoutOperandBundles();
      NewLI->insertBefore(LI->getIterator());
      NewLI->takeName(LI);
      LI->replaceAllUsesWith(NewLI);
      LI->eraseFromParent();
    } else if (auto *SI = dyn_cast<StoreInst>(I)) {
      for (unsigned k = 2, e = SI->getNumOperands(); k != e; ++k)
        DeadBundleArgs.push_back(SI->getOperand(k));
      StoreInst *NewSI = SI->cloneWithoutOperandBundles();
      NewSI->insertBefore(SI->getIterator());
      SI->eraseFromParent();
    }
  }
  if (!DeadBundleArgs.empty())
    RecursivelyDeleteTriviallyDeadInstructionsPermissive(DeadBundleArgs);

  PreservedAnalyses PA;
  PA.preserveSet<CFGAnalyses>();
  return PA;
}
