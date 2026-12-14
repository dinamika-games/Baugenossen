using System;
using System.Collections.Generic;
using System.Threading;
using Baugenossen.Vision;
using Xunit;

namespace Baugenossen.Tests
{
    public class BackgroundSearchTests
    {
        private static Frame MakeFrame(double timestamp) => new(new byte[2 * 2 * 3], 2, 2, timestamp);

        private static Pose MakePose(float score)
        {
            var keypoints = new Keypoint[Pose.KeypointCount];
            for (int i = 0; i < keypoints.Length; i++)
            {
                keypoints[i] = new Keypoint(0f, 0f, score);
            }

            return new Pose(keypoints, new BoundingBox(0f, 0f, 1f, 1f), score);
        }

        [Fact]
        public void Start_returns_at_once_while_the_search_runs()
        {
            using var release = new ManualResetEventSlim(false);
            using var search = new BackgroundSearch(
                (frame, found) =>
                {
                    release.Wait();
                    found.Add(MakePose((float)frame.Timestamp));
                }
            );

            Assert.True(search.Start(MakeFrame(0.5)));
            Assert.True(search.Pending);
            Assert.Null(search.TryTake());
            Assert.False(search.Start(MakeFrame(1.0)));

            release.Set();
            var found = search.Wait();
            Assert.NotNull(found);
            Assert.Equal(0.5f, found![0].Score, 3);
            Assert.False(search.Pending);
            Assert.Null(search.Wait());
        }

        [Fact]
        public void A_done_search_is_taken_once()
        {
            using var search = new BackgroundSearch((frame, found) => found.Add(MakePose(0.9f)));
            Assert.Null(search.TryTake());
            search.Start(MakeFrame(0.0));

            List<Pose>? found = null;
            var deadline = DateTime.UtcNow.AddSeconds(5);
            while (found == null && DateTime.UtcNow < deadline)
            {
                found = search.TryTake();
            }

            Assert.NotNull(found);
            Assert.Single(found!);
            Assert.Null(search.TryTake());
            Assert.True(search.Start(MakeFrame(1.0)));
            search.Wait();
        }

        [Fact]
        public void A_failed_search_fails_the_take()
        {
            using var search = new BackgroundSearch(
                (frame, found) => throw new InvalidOperationException("The model failed.")
            );
            search.Start(MakeFrame(0.0));
            Assert.Throws<InvalidOperationException>(() => search.Wait());
            Assert.False(search.Pending);
        }
    }
}
