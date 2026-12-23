import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../data/auth_repository.dart';
import '../data/seed_repository.dart';
import '../data/user_repository.dart';
import '../domain/catalog.dart';
import '../domain/program.dart';

final seedRepositoryProvider = Provider<SeedRepository>(
  (ref) => SeedRepository(rootBundle),
);

final catalogProvider = FutureProvider<Catalog>(
  (ref) => ref.watch(seedRepositoryProvider).loadCatalog(),
);

final programSeedProvider = FutureProvider<ProgramSeed>(
  (ref) => ref.watch(seedRepositoryProvider).loadProgram(),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(FirebaseAuth.instance, GoogleSignIn.instance),
);

/// Signed-in user, re-emitted on profile changes (display name).
final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).userChanges(),
);

final userRepositoryProvider = Provider<UserRepository>(
  (ref) => UserRepository(FirebaseFirestore.instance),
);

/// Today's program day of the signed-in user, live from Firestore (cache
/// first, so it also works offline).
final todayProgramProvider = StreamProvider<ProgramDaySnapshot?>((ref) {
  final uid = ref.watch(authStateProvider.select((user) => user.value?.uid));
  if (uid == null) return Stream.value(null);
  final dayId = ProgramDay.dayIdForWeekday(DateTime.now().weekday);
  return ref.watch(userRepositoryProvider).watchProgramDay(uid, dayId);
});
