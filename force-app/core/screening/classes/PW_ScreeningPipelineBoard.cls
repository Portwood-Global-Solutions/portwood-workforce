/**
 * The Screening Board for PW_ScreeningPipelineService (getBoard): a column per step of one plan,
 * and a card for each person on the first step they have not finished. Reads through
 * PW_ScreeningPipelineSelector in user mode.
 */
public with sharing class PW_ScreeningPipelineBoard {
    private final PW_ScreeningPipelineSelector selector;

    /**
     * Builds the helper.
     * @param selector the Pipeline selector
     */
    public PW_ScreeningPipelineBoard(PW_ScreeningPipelineSelector selector) {
        this.selector = selector;
    }

    /**
     * The board for one plan. People who finished every step are not on it.
     * @param planId the plan
     * @return the columns in step order
     */
    public List<PW_ScreeningBoardColumnDto> columns(Id planId) {
        List<PW_Screening_Plan__c> found = selector.plansWithSteps(new Set<Id>{ planId });
        if (found.isEmpty()) {
            throw PW_Exception.validation(PW_ScreeningPipelineService.LABEL_NOT_FOUND, 'The plan is gone or hidden');
        }
        Map<Id, PW_ScreeningBoardColumnDto> columnOf = new Map<Id, PW_ScreeningBoardColumnDto>();
        List<PW_ScreeningBoardColumnDto> columns = new List<PW_ScreeningBoardColumnDto>();
        Map<Id, Integer> orderOf = new Map<Id, Integer>();
        for (PW_Screening_Step__c step : found[0].PW_Steps__r) {
            PW_ScreeningBoardColumnDto column = new PW_ScreeningBoardColumnDto();
            column.stepId = step.Id;
            column.stepName = step.Name;
            column.stepType = step.PW_Step_Type__c;
            column.sortOrder = step.PW_Order__c?.intValue();
            column.cards = new List<PW_ScreeningCardDto>();
            columnOf.put(step.Id, column);
            columns.add(column);
            orderOf.put(step.Id, orderOf.size());
        }
        for (List<PW_Volunteer_Screening__c> person : byPerson(selector.progressOnSteps(columnOf.keySet()))) {
            PW_ScreeningCardDto card = currentCard(person, orderOf);
            if (card != null) {
                columnOf.get(card.stepId).cards.add(card);
            }
        }
        return columns;
    }

    // The progress records grouped by person, keeping the selector's order (by name).
    private static List<List<PW_Volunteer_Screening__c>> byPerson(List<PW_Volunteer_Screening__c> records) {
        Map<Id, List<PW_Volunteer_Screening__c>> progressOf = new Map<Id, List<PW_Volunteer_Screening__c>>();
        for (PW_Volunteer_Screening__c progress : records) {
            if (!progressOf.containsKey(progress.PW_Contact__c)) {
                progressOf.put(progress.PW_Contact__c, new List<PW_Volunteer_Screening__c>());
            }
            progressOf.get(progress.PW_Contact__c).add(progress);
        }
        return progressOf.values();
    }

    // The card for the first step, in plan order, that the person has not finished. Their time on
    // it counts from the latest day they finished a step before it, or from the day they joined.
    private static PW_ScreeningCardDto currentCard(List<PW_Volunteer_Screening__c> person, Map<Id, Integer> orderOf) {
        List<PW_Volunteer_Screening__c> inOrder = new List<PW_Volunteer_Screening__c>(orderOf.size());
        for (PW_Volunteer_Screening__c progress : person) {
            inOrder[orderOf.get(progress.PW_Screening_Step__c)] = progress;
        }
        Date since;
        for (PW_Volunteer_Screening__c progress : inOrder) {
            if (progress != null && !PW_ScreeningPipelineService.DONE.contains(progress.PW_Status__c)) {
                return PW_ScreeningPipelineService.toCard(progress, since);
            }
            since = latest(since, progress?.PW_Completed_On__c);
        }
        return null;
    }

    private static Date latest(Date one, Date other) {
        return one == null || other > one ? other : one;
    }
}
