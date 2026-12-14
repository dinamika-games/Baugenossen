using System;
using System.Collections.Generic;
using System.Threading.Tasks;

// NOTE (mristin):
// The files in core/ must not depend on Godot so that we can unit-test the
// vision outside of the engine. See tests/Baugenossen.Tests.

namespace Baugenossen.Vision
{
    /// <summary>Look for the people in a frame on another thread, one frame at a time.</summary>
    /// <remarks>
    /// <para>
    /// The pose thread follows the player on every frame and only starts the
    /// search, then takes its result on a later frame: a search with RTMO, run
    /// on the pose thread once a second, held up the following of the player
    /// for longer than the controls wait (0.25 s) on a slow laptop, so the hook
    /// froze about once a second (the pose log of 2026-12-05,
    /// recheck-freezes).
    /// </para>
    /// <para>Use it from a single thread only (the search itself runs on the thread pool).</para>
    /// </remarks>
    public sealed class BackgroundSearch : IDisposable
    {
        private readonly Action<Frame, List<Pose>> _search;
        private Task<List<Pose>>? _running;

        /// <param name="search">Fill the list with the people found in the frame.</param>
        public BackgroundSearch(Action<Frame, List<Pose>> search)
        {
            _search = search;
        }

        /// <summary>Whether a search runs and its result was not taken yet.</summary>
        public bool Pending => _running != null;

        /// <summary>Start a search of the frame, unless one is pending; whether it started.</summary>
        public bool Start(Frame frame)
        {
            if (_running != null)
            {
                return false;
            }

            _running = Task.Run(
                () =>
                {
                    var found = new List<Pose>();
                    _search(frame, found);
                    return found;
                }
            );
            return true;
        }

        /// <summary>The people found, if the search is done (once), else null.</summary>
        /// <exception cref="Exception">The search failed.</exception>
        public List<Pose>? TryTake()
        {
            if (_running == null || !_running.IsCompleted)
            {
                return null;
            }

            return Take();
        }

        /// <summary>Wait for the pending search and give its result, or null without one.</summary>
        /// <exception cref="Exception">The search failed.</exception>
        public List<Pose>? Wait()
        {
            return _running == null ? null : Take();
        }

        private List<Pose> Take()
        {
            var running = _running!;
            _running = null;
            return running.GetAwaiter().GetResult();
        }

        /// <summary>Wait for the pending search, so that its model can be disposed.</summary>
        public void Dispose()
        {
            try
            {
                Wait();
            }
            catch (Exception)
            {
                // NOTE (mristin):
                // We are shutting down; the failure does not matter anymore.
            }
        }
    }
}  // namespace Baugenossen.Vision
