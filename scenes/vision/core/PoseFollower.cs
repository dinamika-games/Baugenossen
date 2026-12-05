using System;
using System.Collections.Generic;
using System.Diagnostics;

// NOTE (mristin):
// The files in core/ must not depend on Godot so that we can unit-test the
// vision outside of the engine. See tests/Baugenossen.Tests.

namespace Baugenossen.Vision
{
    /// <summary>Tell which model found a pose.</summary>
    public enum PoseSource
    {
        /// <summary>Nobody was found.</summary>
        None,

        /// <summary>RTMO, which looks at the whole picture.</summary>
        Rtmo,

        /// <summary>RTMPose-t, which follows the player in the box of the previous frame.</summary>
        RtmPose,
    }

    /// <summary>Hold what the vision found in one frame; immutable.</summary>
    public sealed class VisionSnapshot
    {
        /// <summary>The time of the frame, on the clock of the vision service.</summary>
        public double Timestamp { get; init; }

        public int Width { get; init; }
        public int Height { get; init; }

        /// <summary>
        /// The pose of each player, or null for a player who is not in the
        /// picture; with two players, each in their own half of the picture (see
        /// <see cref="PlayerSplit"/>).
        /// </summary>
        public IReadOnlyList<Pose?> Players { get; init; } = Array.Empty<Pose?>();

        /// <summary>Which model found the pose of each player.</summary>
        public IReadOnlyList<PoseSource> Sources { get; init; } = Array.Empty<PoseSource>();

        /// <summary>How long the poses took, in milliseconds.</summary>
        public double InferenceMs { get; init; }
    }

    /// <summary>Find the players with RTMO, and follow each with RTMPose-t.</summary>
    /// <remarks>
    /// <para>
    /// RTMPose-t follows a player on every frame, in the box of their previous
    /// pose. RTMO, which is slower, runs while some player is not followed (at
    /// the start, and when a player was lost or left their half of the
    /// picture), and once every <see cref="RecheckSeconds"/> anyway, so that a
    /// clearly larger person (see <see cref="PlayerSelection.ShouldSwitch"/>)
    /// takes over from a small figure in the background, which RTMPose-t would
    /// otherwise follow for ever. That recheck runs in the background (see
    /// <see cref="BackgroundSearch"/>), and a later frame takes its result,
    /// while RTMPose-t goes on following the player.
    /// </para>
    /// <para>The instance is not thread-safe; use it from a single thread only.</para>
    /// </remarks>
    public sealed class PoseFollower : IDisposable
    {
        /// <summary>RTMO picks the players by the key points of at least this score.</summary>
        public float KeypointThreshold = 0.5f;

        /// <summary>How often RTMO looks for a closer person while all players are followed, in seconds.</summary>
        public double RecheckSeconds = 1.0;

        private double _lastSearch = double.NegativeInfinity;

        private readonly RtmoPoseEstimator _finder;
        private readonly BackgroundSearch _recheck;
        private readonly RtmPoseTracker[] _trackers;
        private readonly List<Pose> _found = new();

        /// <param name="rtmoModel">The bytes of the RTMO model.</param>
        /// <param name="rtmPoseModel">The bytes of the RTMPose-t model.</param>
        public PoseFollower(byte[] rtmoModel, byte[] rtmPoseModel, int threads = 2)
        {
            _finder = new RtmoPoseEstimator(rtmoModel, threads);
            _recheck = new BackgroundSearch(_finder.Estimate);
            _trackers = new RtmPoseTracker[PlayerSplit.MaxPlayers];
            try
            {
                for (int i = 0; i < _trackers.Length; i++)
                {
                    _trackers[i] = new RtmPoseTracker(rtmPoseModel, 1);
                }
            }
            catch
            {
                Dispose();
                throw;
            }
        }

        /// <summary>Find the poses of the players (1 or 2) in the frame.</summary>
        public VisionSnapshot Process(Frame frame, int playerCount = 1)
        {
            var stopwatch = Stopwatch.StartNew();
            int count = Math.Clamp(playerCount, 1, PlayerSplit.MaxPlayers);
            var players = new Pose?[count];
            var sources = new PoseSource[count];

            bool anyLost = false;
            for (int i = 0; i < count; i++)
            {
                var pose = _trackers[i].Track(frame);
                if (pose != null && !InHalf(pose, frame.Width, i, count))
                {
                    _trackers[i].Lose();
                    pose = null;
                }

                players[i] = pose;
                sources[i] = pose != null ? PoseSource.RtmPose : PoseSource.None;
                anyLost |= pose == null;
            }

            for (int i = count; i < _trackers.Length; i++)
            {
                _trackers[i].Lose();
            }

            if (anyLost)
            {
                // NOTE (mristin):
                // Nobody to follow: we must wait for RTMO anyway. A recheck
                // still running uses the same model, so it must end first; its
                // older result is of no use now.
                _recheck.Wait();
                _lastSearch = frame.Timestamp;
                _finder.Estimate(frame, _found);
                Seed(_found, players, sources, frame.Width, count);
            }
            else
            {
                var found = _recheck.TryTake();
                if (found != null)
                {
                    Seed(found, players, sources, frame.Width, count);
                }
                else if (!_recheck.Pending && frame.Timestamp - _lastSearch >= RecheckSeconds)
                {
                    _lastSearch = frame.Timestamp;
                    _recheck.Start(frame);
                }
            }

            return new VisionSnapshot
            {
                Timestamp = frame.Timestamp,
                Width = frame.Width,
                Height = frame.Height,
                Players = players,
                Sources = sources,
                InferenceMs = stopwatch.Elapsed.TotalMilliseconds,
            };
        }

        /// <summary>
        /// Follow the people RTMO found: a player not followed, or a clearly
        /// larger person than the one followed.
        /// </summary>
        private void Seed(List<Pose> found, Pose?[] players, PoseSource[] sources, int frameWidth, int count)
        {
            for (int i = 0; i < count; i++)
            {
                var pose = PlayerSelection.Pick(found, KeypointThreshold, frameWidth, i, count);
                if (pose == null)
                {
                    continue;
                }

                var followed = players[i];
                if (followed != null && !PlayerSelection.ShouldSwitch(followed, pose, KeypointThreshold))
                {
                    continue;
                }

                if (_trackers[i].Seed(pose))
                {
                    players[i] = pose;
                    sources[i] = PoseSource.Rtmo;
                }
            }
        }

        /// <summary>Whether the pose is still in the half of the player (any pose with one player).</summary>
        private bool InHalf(Pose pose, int frameWidth, int player, int playerCount)
        {
            if (playerCount <= 1)
            {
                return true;
            }

            var head = pose.Head(KeypointThreshold);
            float x = head?.X ?? pose.Box.CenterX;
            return PlayerSplit.PlayerOf(x, frameWidth, playerCount) == player;
        }

        public void Dispose()
        {
            _recheck?.Dispose();
            foreach (var tracker in _trackers)
            {
                tracker?.Dispose();
            }

            _finder?.Dispose();
        }
    }
}  // namespace Baugenossen.Vision
