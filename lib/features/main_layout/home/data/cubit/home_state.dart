
import 'package:smart_installment_management/features/auth/data/model/user_model.dart';
import 'package:smart_installment_management/features/main_layout/customers/data/model/customer_model.dart';
import 'package:smart_installment_management/features/main_layout/home/data/model/daily_collection_model.dart';

abstract class HomeState {}

class HomeInitial extends HomeState {}

class HomeLoading extends HomeState {}

class HomeSuccess extends HomeState {
  final UserModel user;

  final double cashPartner;
  final double outMoney;
  final double trackerBalance;
  final double newCapital;

  final int groupsCount;
  final double monthTarget;
  final double monthCollection;
  final double collectionPercentage;

  final int customersCount;
  final double todayCollection;
  final int todayCustomersCount;
  final List<DailyCollectionModel> dailyCollections;

  final int delinquentCustomersCount;
  final List<CustomerModel> delinquentCustomers;

  HomeSuccess(
      this.user, {
        this.cashPartner = 0,
        this.outMoney = 0,
        this.trackerBalance = 0,
        this.newCapital = 0,
        this.groupsCount = 0,
        this.monthTarget = 0,
        this.monthCollection = 0,
        this.collectionPercentage = 0,
        this.customersCount = 0,
        this.todayCollection = 0,
        this.todayCustomersCount = 0,
        this.dailyCollections = const [],
        this.delinquentCustomersCount = 0,
        this.delinquentCustomers = const [],
      });
}

class HomeError extends HomeState {
  final String message;

  HomeError(this.message);
}
