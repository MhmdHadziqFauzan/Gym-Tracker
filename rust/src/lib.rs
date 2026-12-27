//! `gym_core`: pure domain logic of Gym Tracker, called from Flutter through
//! flutter_rust_bridge. No I/O, no network, no system clock (spec 2.1).

pub mod api;
mod backup;
mod date;
mod day_plan;
mod frb_generated;
mod gear;
mod habits;
mod muscles;
mod progression;
mod records;
mod session;
mod stats;
mod weight;
