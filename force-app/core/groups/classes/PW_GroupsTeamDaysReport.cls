/**
 * Adds up the partner report: approved hours per corporate partner and person, from Time Entries
 * and from shift Assignments (decision D4), then one row per company with its people, hours, rate,
 * and matching amount. The amount stops at the company's Yearly Match Limit.
 */
public inherited sharing class PW_GroupsTeamDaysReport {
    private final Map<Id, Map<Id, Decimal>> hoursByPerson = new Map<Id, Map<Id, Decimal>>();

    /**
     * Adds summed hours rows with the aliases accountId, contactId, and hours.
     * @param rows the rows
     * @return this report
     */
    public PW_GroupsTeamDaysReport add(List<AggregateResult> rows) {
        for (AggregateResult row : rows) {
            Id accountId = (Id) row.get('accountId');
            Decimal hours = (Decimal) row.get('hours');
            if (accountId != null && hours != null) {
                addHours(accountId, (Id) row.get('contactId'), hours);
            }
        }
        return this;
    }

    /**
     * The companies with hours.
     * @return the Account Ids
     */
    public Set<Id> companyIds() {
        return hoursByPerson.keySet();
    }

    /**
     * One row per company, by company name.
     * @param partners the companies with their matching terms
     * @return the rows
     */
    public List<PW_PartnerReportRowDto> rows(Map<Id, Account> partners) {
        List<PW_PartnerReportRowDto> rows = new List<PW_PartnerReportRowDto>();
        for (Account partner : partners.values()) {
            rows.add(row(partner, hoursByPerson.get(partner.Id)));
        }
        rows.sort(new ByCompanyName());
        return rows;
    }

    private void addHours(Id accountId, Id contactId, Decimal hours) {
        if (!hoursByPerson.containsKey(accountId)) {
            hoursByPerson.put(accountId, new Map<Id, Decimal>());
        }
        Map<Id, Decimal> people = hoursByPerson.get(accountId);
        people.put(contactId, (people.containsKey(contactId) ? people.get(contactId) : 0) + hours);
    }

    private static PW_PartnerReportRowDto row(Account partner, Map<Id, Decimal> hoursByContact) {
        Decimal hours = 0;
        for (Decimal each : hoursByContact.values()) {
            hours += each;
        }
        Decimal rate = partner.PW_Matching_Rate__c == null ? 0 : partner.PW_Matching_Rate__c;
        Decimal amount = (hours * rate).setScale(2, System.RoundingMode.HALF_UP);
        if (partner.PW_Annual_Match_Cap__c != null && amount > partner.PW_Annual_Match_Cap__c) {
            amount = partner.PW_Annual_Match_Cap__c.setScale(2);
        }
        PW_PartnerReportRowDto row = new PW_PartnerReportRowDto();
        row.accountId = partner.Id;
        row.companyName = partner.Name;
        row.volunteers = hoursByContact.size();
        row.hours = hours;
        row.matchingRate = rate.setScale(2);
        row.matchingAmount = amount;
        return row;
    }

    /**
     * Sorts partner report rows by company name.
     */
    private class ByCompanyName implements System.Comparator<PW_PartnerReportRowDto> {
        /**
         * Compares two rows by company name.
         * @param left one row
         * @param right the other row
         * @return negative, zero, or positive
         */
        public Integer compare(PW_PartnerReportRowDto left, PW_PartnerReportRowDto right) {
            return left.companyName.compareTo(right.companyName);
        }
    }
}
