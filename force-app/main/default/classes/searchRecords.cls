    public with sharing class searchRecords {

    public static List<List<SObject>> searchPeopleName(String Name){
    List<List<SObject>> result = [Find
    :Name in all fields
    returning
    Consultant__c(Id, Name , First_Name__c,Last_Name__c),
    Contact(Id, Name )
    With USER_MODE
    ];
    return result;
    }
    public  static List<List<SObject>> searchPeoplegender(String Name , string gender){
    List<List<SObject>> result = [Find
    :Name in all fields
    returning
    Consultant__c(Id, Name , First_Name__c,Last_Name__c, Gender__c where gender__c = :gender),
    Contact(Id, Name Where GenderIdentity = :gender)
    With USER_MODE
    ];
    return result;
  } 

  public static List<List<SObject>> searchPeopleNameJob(String Name){
    List<List<SObject>> result  = [
        Find :Name in all fields 
returning
Position__c(Description__c,Status__c, Id,Name) 

with 
user_mode

        ];
        return result;
  }
}



