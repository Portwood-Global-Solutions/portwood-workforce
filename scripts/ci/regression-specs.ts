// Picks the regression spec files for a run of scripts/ci/regression.ts. Kept apart so it can be tested:
// node --test scripts/ci/regression-specs.test.ts
//
// A card names its specs in test_plan.regression (api and ui). A card that names none, such as a
// catch-up card (section: catchup), has no scripts of its own and is skipped. A card that names a spec
// that is not on disk yet is an error: the regression generator writes its skeleton.

export interface SpecCard {
    readonly id: string;
    readonly test_plan: { readonly regression: { readonly api?: string; readonly ui?: string } };
}

export interface SpecChoice {
    /** Spec files to run, repo-relative. */
    readonly files: string[];
    /** Cards that name no regression spec, so have nothing to run. */
    readonly skipped: string[];
}

/** Thrown for a card that is not in the score or whose named spec is missing. */
export class SpecError extends Error {}

/**
 * The spec files of the chosen cards, or every card's when none is chosen.
 * @param cards every task card
 * @param cardIds the cards asked for; empty means every card
 * @param exists whether a repo-relative path is on disk
 */
export function chooseSpecs(
    cards: readonly SpecCard[],
    cardIds: readonly string[],
    exists: (path: string) => boolean
): SpecChoice {
    const chosen = cardIds.length > 0 ? cardIds : cards.map((card) => card.id);
    const files: string[] = [];
    const skipped: string[] = [];
    for (const id of chosen) {
        const card = cards.find((item) => item.id === id);
        if (!card) {
            throw new SpecError(`No task card ${id} in score/tasks.`);
        }
        const named = [card.test_plan.regression.api, card.test_plan.regression.ui].filter(
            (path): path is string => !!path
        );
        if (named.length === 0) {
            skipped.push(id);
            continue;
        }
        const missing = named.filter((path) => !exists(path));
        if (missing.length > 0) {
            throw new SpecError(
                `${id} has no regression scripts yet (${missing.join(', ')}). Run: node tools/generators/regression/index.ts`
            );
        }
        files.push(...named);
    }
    return { files, skipped };
}
