public with sharing class RecruitmentService {
    public class RecruitmentException extends Exception {}

    public static List<String> getConsultantNames(Id employerId) {
        if (employerId == null) {
            throw new RecruitmentException('Employer Id is required.');
        }

        if (employerId.getSObjectType() != Account.SObjectType) {
            throw new RecruitmentException('The Id must belong to an Account.');
        }

        List<Account> accounts = [
            SELECT Id
            FROM Account
            WHERE Id = :employerId
            WITH USER_MODE
            LIMIT 1
        ];

        if (accounts.isEmpty()) {
            throw new RecruitmentException(
                'Employer Account does not exist or is not accessible.'
            );
        }

        List<String> names = new List<String>();
        Set<Id> seenConsultantIds = new Set<Id>();

        for (Hiring__c hiring : [
            SELECT Consultant__c,
                   Consultant__r.First_Name__c,
                   Consultant__r.Last_Name__c
                 FROM Hiring__c
            WHERE Employer__c = :employerId
              AND Consultant__c != null
            WITH USER_MODE
            ORDER BY Consultant__r.Last_Name__c, Consultant__r.First_Name__c
        ]) {
            if (seenConsultantIds.add(hiring.Consultant__c)) {
                String firstName = hiring.Consultant__r.First_Name__c;
                String lastName = hiring.Consultant__r.Last_Name__c;

                names.add(
                    String.isBlank(firstName) ? lastName : firstName + ' ' + lastName
                );
            }
        }

        return names;
    }

    public static Map<Id, Set<Id>> getConsultantsByEmployer() {
        return getConsultantsByEmployer(null);
    }

    public static Map<Id, Set<Id>> getConsultantsByEmployer(Set<Id> employerIds) {
        Map<Id, Set<Id>> result = new Map<Id, Set<Id>>();

        if (employerIds != null && employerIds.isEmpty()) {
            return result;
        }

        List<Hiring__c> hirings;

        if (employerIds == null) {
            hirings = [
                SELECT Employer__c, Consultant__c
                FROM Hiring__c
                WHERE Employer__c != null
                  AND Consultant__c != null
                WITH USER_MODE
            ];
        } else {
            hirings = [
                SELECT Employer__c, Consultant__c
                FROM Hiring__c
                WHERE Employer__c IN :employerIds
                  AND Consultant__c != null
                WITH USER_MODE
            ];
        }

        for (Hiring__c hiring : hirings) {
            if (!result.containsKey(hiring.Employer__c)) {
                result.put(hiring.Employer__c, new Set<Id>());
            }

            result.get(hiring.Employer__c).add(hiring.Consultant__c);
        }

        return result;
    }

    public static Integer countWorkingDays(Date startDate, Date endDate) {
        if (startDate == null || endDate == null || startDate == endDate) {
            return 0;
        }

        Date firstDate = startDate < endDate ? startDate : endDate;
        Date lastDate = startDate < endDate ? endDate : startDate;

        // Dono endpoint dates exclude hote hain.
        Integer daysBetween = firstDate.daysBetween(lastDate) - 1;
        if (daysBetween <= 0) {
            return 0;
        }

        // 1900-01-01 Monday tha. Pehla counted din firstDate ke agle din hai.
        Integer weekdayOffset =
            Date.newInstance(1900, 1, 1).daysBetween(firstDate) + 1;
        Integer firstWeekday = Math.mod(
            Math.mod(weekdayOffset, 7) + 7,
            7
        ); // Monday=0, Sunday=6

        Integer workdays = (daysBetween / 7) * 5;
        Integer remainingDays = Math.mod(daysBetween, 7);

        for (Integer i = 0; i < remainingDays; i++) {
            Integer weekday = Math.mod(firstWeekday + i, 7);
            if (weekday < 5) {
                workdays++;
            }
        }

        return workdays;
    }

    public class OrgObjectNames {
        public List<String> standardObjects { get; private set; }
        public List<String> customObjects { get; private set; }

        public OrgObjectNames(
            List<String> standardNames,
            List<String> customNames
        ) {
            standardObjects = standardNames;
            customObjects = customNames;
        }
    }

    private static OrgObjectNames cachedObjectNames;

    public static OrgObjectNames listOrgObjects() {
        if (cachedObjectNames == null) {
            List<String> standardNames = new List<String>();
            List<String> customNames = new List<String>();

            for (Schema.SObjectType objectType :
                 Schema.getGlobalDescribe().values()) {
                Schema.DescribeSObjectResult details =
                    objectType.getDescribe();

                if (details.isCustom()) {
                    customNames.add(details.getName());
                } else {
                    standardNames.add(details.getName());
                }
            }

            standardNames.sort();
            customNames.sort();

            cachedObjectNames =
                new OrgObjectNames(standardNames, customNames);
        }

        return cachedObjectNames;
    }
}