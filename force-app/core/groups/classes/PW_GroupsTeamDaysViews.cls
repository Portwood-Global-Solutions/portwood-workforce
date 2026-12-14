/**
 * Builds the TeamDayView answers: each request with the closed dates inside its dates. A closed date
 * counts for a request when it closes every location (no program and no location) or the request's
 * program.
 */
public inherited sharing class PW_GroupsTeamDaysViews {
    private final PW_GroupsTeamDaysSelector selector;

    /**
     * Builds views with closed dates read through a selector.
     * @param selector the selector
     */
    public PW_GroupsTeamDaysViews(PW_GroupsTeamDaysSelector selector) {
        this.selector = selector;
    }

    /**
     * One view per request, in order, reading the closed dates for all of them in one query.
     * @param requests the requests
     * @return the views
     */
    public List<PW_TeamDayViewDto> of(List<PW_Team_Day_Request__c> requests) {
        Date firstDay;
        Date lastDay;
        Set<Id> programIds = new Set<Id>();
        for (PW_Team_Day_Request__c request : requests) {
            if (hasDates(request)) {
                firstDay = earlier(firstDay, request.PW_Earliest_Date__c);
                lastDay = later(lastDay, request.PW_Latest_Date__c);
            }
            if (request.PW_Program__c != null) {
                programIds.add(request.PW_Program__c);
            }
        }
        List<PW_Closed_Date__c> closed = firstDay == null
            ? new List<PW_Closed_Date__c>()
            : selector.closedDatesBetween(firstDay, lastDay, programIds);
        List<PW_TeamDayViewDto> views = new List<PW_TeamDayViewDto>();
        for (PW_Team_Day_Request__c request : requests) {
            views.add(view(request, closed));
        }
        return views;
    }

    private static PW_TeamDayViewDto view(PW_Team_Day_Request__c request, List<PW_Closed_Date__c> closed) {
        PW_TeamDayViewDto view = new PW_TeamDayViewDto();
        view.requestId = request.Id;
        view.companyName = request.PW_Company_Name__c;
        view.contactName = request.PW_Requester_Name__c;
        view.contactEmail = request.PW_Requester_Email__c;
        view.headcount = request.PW_Headcount__c?.intValue();
        view.earliestDate = request.PW_Earliest_Date__c;
        view.latestDate = request.PW_Latest_Date__c;
        view.interests = request.PW_Interests__c;
        view.status = request.PW_Status__c;
        view.eventId = request.PW_Event__c;
        view.closedDays = new List<PW_ClosedDayFlagDto>();
        for (PW_Closed_Date__c day : closed) {
            if (isInside(day, request)) {
                view.closedDays.add(flag(day));
            }
        }
        return view;
    }

    private static PW_ClosedDayFlagDto flag(PW_Closed_Date__c day) {
        PW_ClosedDayFlagDto flag = new PW_ClosedDayFlagDto();
        flag.closedOn = day.PW_Date__c;
        flag.reason = String.isBlank(day.PW_Reason__c) ? day.Name : day.PW_Reason__c;
        return flag;
    }

    private static Boolean hasDates(PW_Team_Day_Request__c request) {
        return request.PW_Earliest_Date__c != null && request.PW_Latest_Date__c != null;
    }

    private static Boolean isInside(PW_Closed_Date__c day, PW_Team_Day_Request__c request) {
        return hasDates(request) &&
            day.PW_Date__c >= request.PW_Earliest_Date__c &&
            day.PW_Date__c <= request.PW_Latest_Date__c &&
            (day.PW_Program__c == null ||
            day.PW_Program__c == request.PW_Program__c);
    }

    private static Date earlier(Date current, Date candidate) {
        return current == null || candidate < current ? candidate : current;
    }

    private static Date later(Date current, Date candidate) {
        return current == null || candidate > current ? candidate : current;
    }
}
